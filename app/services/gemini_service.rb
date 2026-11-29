require 'net/http'
require 'json'
require 'uri'
require 'openssl'
require 'resolv'

class GeminiService
  BASE_URL        = 'https://generativelanguage.googleapis.com/v1beta/models'.freeze
  FALLBACK_MODELS = %w[gemini-2.5-flash gemini-2.5-flash-lite gemini-3.5-flash].freeze

  COMBAT_ONLY_SCHEMA = {
    type: 'OBJECT',
    properties: {
      combat_outcomes: {
        type: 'ARRAY',
        items: {
          type: 'OBJECT',
          properties: {
            result_id: { type: 'INTEGER' },
            blasted:   { type: 'INTEGER' },
            fled:      { type: 'INTEGER' },
            captured:  { type: 'INTEGER' },
            captor_id: { type: 'INTEGER', nullable: true },
            blocked:   { type: 'BOOLEAN' },
            shield:    { type: 'INTEGER' },
            hull:      { type: 'INTEGER' }
          },
          required: %w[result_id blasted fled captured captor_id blocked shield hull]
        }
      }
    },
    required: %w[combat_outcomes]
  }.freeze

  UNIT_STAT_COLUMNS = %w[
    name acronym type terrain faction_mask hyperdrive credits producing_time
    influence_ratio weight capacity groupable carriable armable armory
    shield hull laser_attack ion_attack ordnance_attack maneuverability
    speed armor_class acceleration morale siege_power force_power
    command_bonus rank
  ].freeze

  attr_reader :last_error

  def initialize(round = nil)
    @round = round || Round.current
    @last_error = nil
  end

  def ask(system_prompt:, user_prompt:, temperature: 0.7, max_output_tokens: 4096, response_mime_type: nil, response_schema: nil, disable_thinking: false)
    @last_error = nil
    api_key = fetch_api_key
    if api_key.blank?
      @last_error = 'Chave da API do Gemini não configurada'
      return nil
    end

    request_with_resilience(
      api_key: api_key,
      system_prompt: system_prompt,
      user_prompt: user_prompt,
      temperature: temperature,
      max_output_tokens: max_output_tokens,
      response_mime_type: response_mime_type,
      response_schema: response_schema,
      disable_thinking: disable_thinking
    )
  end

  # MÉTODO 1: Exclusivo para resolver combates e preencher a tabela results
  def resolve_combats!
    return false unless @round

    current_results = Result.where(round: @round).includes(:unit, :squad, :planet, :captor, :carrier, :armament, :fleet).to_a
    if current_results.empty?
      @round.update!(combat_simulated: true)
      return true
    end

    # Se todos os planetas em combate já tiveram resultados preenchidos manualmente (XWA/RPG), não precisa chamar a IA
    if current_results.all? { |r| manual_result_filled?(r) }
      @round.update!(combat_simulated: true)
      return true
    end

    if fetch_api_key.blank?
      @last_error = 'Chave da API do Gemini não configurada'
      return false
    end

    briefing = build_combat_calculation_briefing(current_results)

    raw_json = ask(
      system_prompt: combat_arbiter_system_prompt,
      user_prompt: "Calcule o desfecho tático exato dos combates do Turno #{@round.number} com base estrita nos dados abaixo:\n\n#{briefing}",
      temperature: 0.1,
      max_output_tokens: 8192,
      response_mime_type: 'application/json',
      response_schema: COMBAT_ONLY_SCHEMA,
      disable_thinking: true
    )

    return false if raw_json.blank?

    cleaned_json = extract_json_object(raw_json)
    data = JSON.parse(cleaned_json)
    outcomes = data['combat_outcomes'] || []
    apply_ai_outcomes!(outcomes, current_results)
    @round.update!(combat_simulated: true)
    true
  rescue JSON::ParserError => e
    @last_error = "JSON inválido retornado pelo árbitro de combate: #{e.message}"
    Rails.logger.error("[GeminiService#resolve_combats!] #{@last_error} | Raw: #{raw_json.to_s[0..500]}")
    false
  rescue StandardError => e
    @last_error = "#{e.class}: #{e.message}"
    Rails.logger.error("[GeminiService#resolve_combats!] Falha no Turno #{@round&.number}: #{@last_error}")
    false
  end

  # MÉTODO 2: Exclusivo para gerar a crônica oficial da HoloNet (texto puro, sem JSON)
  def generate_narrative!
    return nil unless @round

    briefing = build_narrative_briefing
    return save_narrative('Nenhum confronto ou movimentação relevante foi registrado nos sensores neste ciclo.') if briefing.blank?

    if fetch_api_key.blank?
      return save_narrative('Transmissão da HoloNet indisponível: chave da API do Gemini não configurada.')
    end

    narrative_text = ask(
      system_prompt: narrative_system_prompt,
      user_prompt: "Escreva a narrativa oficial da HoloNet para o Turno #{@round.number} considerando os fatos consolidados abaixo:\n\n#{briefing}",
      temperature: 0.75,
      max_output_tokens: 4096,
      disable_thinking: false
    )

    if narrative_text.blank?
      detail = @last_error.present? ? " (#{@last_error})" : ''
      return save_narrative("Transmissão da HoloNet interrompida: falha de comunicação com os retransmissores do Gemini neste turno#{detail}.")
    end

    save_narrative(narrative_text.strip)
  rescue StandardError => e
    Rails.logger.error("[GeminiService#generate_narrative!] Falha no Turno #{@round&.number}: #{e.class} - #{e.message}")
    save_narrative("Falha técnica na transmissão da HoloNet (Turno #{@round&.number}): #{e.message}")
  end

  alias generate! generate_narrative!

  private

  def combat_arbiter_system_prompt
    Setup.current&.effective_combat_prompt || Setup::DEFAULT_COMBAT_SYSTEM_PROMPT
  end

  def narrative_system_prompt
    Setup.current&.effective_narrative_prompt || Setup::DEFAULT_NARRATIVE_SYSTEM_PROMPT
  end

  def extract_json_object(raw)
    text = raw.to_s.strip
    text = text.sub(/\A```(?:json)?\s*/i, '').sub(/\s*```\z/, '').strip
    start_idx = text.index('{')
    end_idx   = text.rindex('}')
    return text if start_idx.nil? || end_idx.nil? || end_idx <= start_idx

    text[start_idx..end_idx]
  end

  def apply_ai_outcomes!(outcomes, current_results)
    results_by_id = current_results.index_by(&:id)
    valid_squad_ids = Squad.pluck(:id)

    outcomes.each do |item|
      res = results_by_id[item['result_id'].to_i]
      next unless res

      attrs = {}

      unless manual_result_filled?(res)
        qty = res.quantity.to_i
        blasted  = item['blasted'].to_i.clamp(0, qty)
        fled     = item['fled'].to_i.clamp(0, qty - blasted)
        captured = item['captured'].to_i.clamp(0, qty - blasted - fled)

        captor_id = item['captor_id'].present? ? item['captor_id'].to_i : nil
        captor_id = nil unless valid_squad_ids.include?(captor_id) && captor_id != res.squad_id
        captured = 0 if captor_id.nil?

        attrs[:blasted]   = blasted
        attrs[:fled]      = fled
        attrs[:captured]  = captured
        attrs[:captor_id] = captor_id
      end

      attrs[:blocked] = ActiveModel::Type::Boolean.new.cast(item['blocked']) unless item['blocked'].nil?

      # Danos em shield e hull aplicam-se EXCLUSIVAMENTE a unidades não agrupáveis (groupable == false)
      if non_groupable_unit?(res.unit)
        if item.key?('shield') && !item['shield'].nil?
          max_shield = [res.shield.to_i, res.unit&.shield.to_i].max
          attrs[:shield] = item['shield'].to_i.clamp(0, max_shield)
        end

        if item.key?('hull') && !item['hull'].nil?
          max_hull = [res.hull.to_i, res.unit&.hull.to_i].max
          attrs[:hull] = item['hull'].to_i.clamp(0, max_hull)
        end

        if attrs[:blasted].to_i >= res.quantity.to_i && res.quantity.to_i > 0
          attrs[:shield] = 0
          attrs[:hull]   = 0
        end
      end

      next if attrs.empty?

      res.allow_ai_resolution = true
      unless res.update(attrs)
        Rails.logger.warn("[GeminiService] Falha validação Result ##{res.id}: #{res.errors.full_messages.join(', ')}")
        res.update_columns(attrs)
      end
    end
  end

  def non_groupable_unit?(unit)
    return false unless unit

    !unit.groupable?
  end

  def manual_result_filled?(result)
    result.blasted.to_i > 0 || result.fled.to_i > 0 || result.captured.to_i > 0 || result.captor_id.present?
  end

  def build_combat_calculation_briefing(current_results)
    lines = []

    involved_units = (current_results.map(&:unit) + current_results.map(&:armament)).compact.uniq
    lines << '=== ATRIBUTOS DAS UNIDADES E ARMAMENTOS (valores 0/false omitidos) ==='
    involved_units.each do |u|
      stats = u.attributes.slice(*UNIT_STAT_COLUMNS).reject { |_, v| v.nil? || v == '' || v == 0 || v == false }
      lines << "#{stats.to_json}"
    end

    current_reports = BattleReport.where(round: @round).includes(:squad).to_a
    if current_reports.any?
      lines << "\n=== ESTRATÉGIAS DOS SQUADS ==="
      current_reports.each do |br|
        next if br.content.blank?

        lines << "Squad ID #{br.squad_id} (#{br.squad&.name}): #{br.content}"
      end
    end

    lines << "\n=== FORÇAS EM COMBATE POR PLANETA ==="
    current_results.group_by(&:planet).each do |planet, planet_results|
      clean_desc = ActionController::Base.helpers.strip_tags(planet_results.first&.description.to_s.gsub(/<br\s*\/?>/i, ' | ')).squish
      lines << "\nPlaneta: #{planet&.name} | #{clean_desc}"

      planet_results.each do |res|
        manual_flag = manual_result_filled?(res)
        row = {
          result_id: res.id,
          squad_id: res.squad_id,
          squad: res.squad&.name,
          unit: res.unit&.name,
          acronym: res.unit&.acronym,
          type: res.unit&.type,
          groupable: res.unit&.groupable?,
          armament: res.armament&.name,
          armament_acronym: res.armament&.acronym,
          quantity: res.quantity,
          current_shield: res.shield,
          max_shield: res.unit&.shield,
          current_hull: res.hull,
          max_hull: res.unit&.hull,
          level: res.level,
          carrier_result_id: res.carrier_id,
          manual_override: manual_flag
        }
        if manual_flag
          row[:blasted]   = res.blasted.to_i
          row[:fled]      = res.fled.to_i
          row[:captured]  = res.captured.to_i
          row[:captor_id] = res.captor_id
        end
        lines << "  - #{row.to_json}"
      end
    end

    lines.join("\n")
  end

  def build_narrative_briefing
    current_results = Result.where(round: @round).includes(:unit, :squad, :planet, :captor, :fleet, :armament).to_a
    all_rounds = Round.where('id <= ?', @round.id).order(id: :asc).to_a
    all_reports = BattleReport.where('round_id <= ?', @round.id).includes(:round, :squad).order(round_id: :asc).to_a

    return '' if current_results.empty? && all_reports.empty?

    lines = []

    past_rounds = all_rounds.select { |r| r.number < @round.number }.last(3)
    reports_by_round = all_reports.group_by(&:round_id)

    if past_rounds.any?
      lines << '=== HISTÓRICO RECENTE DA CAMPANHA (CONTEXTO DE CONTINUIDADE) ==='
      past_rounds.each do |past_r|
        r_reports = reports_by_round[past_r.id] || []
        next if past_r.narrative.blank? && r_reports.empty?

        lines << "\n[Turno #{past_r.number}]"
        lines << "Crônica Oficial: #{past_r.narrative}" if past_r.narrative.present?
        r_reports.each do |br|
          lines << "- #{br.squad&.name}: #{br.content}" if br.content.present?
        end
      end
    end

    lines << "\n=== EVENTOS CONSOLIDADOS DO TURNO #{@round.number} ==="

    current_reports = reports_by_round[@round.id] || []
    if current_reports.any?
      lines << "\n--- ESTRATÉGIAS E RELATOS DOS COMANDANTES ---"
      current_reports.each do |br|
        next if br.content.blank?

        faction_name = br.squad&.faction&.name
        header = faction_name.present? ? "#{br.squad&.name} (#{faction_name})" : br.squad&.name
        lines << "• #{header}: #{br.content}"
      end
    end

    if current_results.any?
      lines << "\n--- RESULTADOS FINAIS DOS COMBATES NO TURNO #{@round.number} ---"
      current_results.group_by(&:planet).each do |planet, results|
        lines << "Setor #{planet&.name || 'Desconhecido'}:"
        results.each do |res|
          squad_name = res.squad&.name || 'Desconhecido'
          unit_name  = res.unit&.name || 'Unidade'
          arm_txt    = res.armament ? " (+#{res.armament.acronym})" : ''
          fleet_desc = res.fleet&.description.present? ? " [#{res.fleet.description.strip}]" : ''
          captor_txt = res.captor ? ", captor: #{res.captor.name}" : ''
          blocked_txt = res.blocked ? ', status: BLOQUEADA/DESATIVADA' : ''
          integrity_txt = if non_groupable_unit?(res.unit) && (res.unit.shield.to_i > 0 || res.unit.hull.to_i > 0)
                            ", shield: #{res.shield.to_i}/#{res.unit.shield.to_i}, hull: #{res.hull.to_i}/#{res.unit.hull.to_i}"
                          else
                            ''
                          end

          lines << "  - [#{squad_name}] #{res.quantity}x #{unit_name}#{arm_txt}#{fleet_desc} (blasted: #{res.blasted.to_i}, fled: #{res.fled.to_i}, captured: #{res.captured.to_i}#{captor_txt}#{blocked_txt}#{integrity_txt})"
        end
      end
    end

    lines.join("\n")
  end

  def fetch_api_key
    Rails.application.credentials.dig(:gemini, :api_key) || ENV['GEMINI_API_KEY']
  end

  def request_with_resilience(api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:)
    discovered = discover_flash_models(api_key)
    models_to_try = (FALLBACK_MODELS + discovered).uniq

    models_to_try.each do |model|
      text = try_model(
        model: model,
        api_key: api_key,
        system_prompt: system_prompt,
        user_prompt: user_prompt,
        temperature: temperature,
        max_output_tokens: max_output_tokens,
        response_mime_type: response_mime_type,
        response_schema: response_schema,
        disable_thinking: disable_thinking
      )
      return text if text.present?
    end

    nil
  end

  def try_model(model:, api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:)
    use_thinking_flag = disable_thinking

    2.times do |attempt|
      status, body = post_to_gemini(
        model: model,
        api_key: api_key,
        system_prompt: system_prompt,
        user_prompt: user_prompt,
        temperature: temperature,
        max_output_tokens: max_output_tokens,
        response_mime_type: response_mime_type,
        response_schema: response_schema,
        disable_thinking: use_thinking_flag
      )

      if status == 200
        parsed = JSON.parse(body)
        candidate = parsed.dig('candidates', 0) || {}
        finish_reason = candidate['finishReason']
        parts = candidate.dig('content', 'parts') || []
        text = parts.map { |p| p['text'] }.compact.join

        if text.present? && finish_reason != 'MAX_TOKENS'
          Rails.logger.info("[GeminiService] Resposta gerada com sucesso usando #{model}")
          return text
        end

        @last_error = "#{model}: HTTP 200 incompleto (#{finish_reason || 'sem texto'})"
        Rails.logger.warn("[GeminiService] #{@last_error}")
        break
      elsif status == 400 && use_thinking_flag && body.to_s.include?('thinking')
        use_thinking_flag = false
        redo
      elsif [429, 503, 504].include?(status)
        @last_error = "#{model}: HTTP #{status}"
        Rails.logger.warn("[GeminiService] #{model} indisponível/lento (HTTP #{status}), tentativa #{attempt + 1}...")
        sleep(2 ** attempt)
      else
        api_msg = (JSON.parse(body).dig('error', 'message') rescue body.to_s[0..120])
        @last_error = "#{model}: HTTP #{status} - #{api_msg}"
        Rails.logger.error("[GeminiService] #{@last_error}")
        break
      end
    end
    nil
  end

  def post_to_gemini(model:, api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:)
    uri = URI("#{BASE_URL}/#{model}:generateContent?key=#{api_key}")
    http = build_http(uri, read_timeout: 55)

    gen_config = {
      temperature: temperature,
      maxOutputTokens: max_output_tokens
    }
    gen_config[:responseMimeType] = response_mime_type if response_mime_type.present?
    gen_config[:responseSchema]   = response_schema if response_schema.present?
    gen_config[:thinkingConfig]   = { thinkingBudget: 0 } if disable_thinking

    payload = {
      systemInstruction: {
        parts: [{ text: system_prompt }]
      },
      contents: [
        {
          role: 'user',
          parts: [{ text: user_prompt }]
        }
      ],
      generationConfig: gen_config
    }

    request = Net::HTTP::Post.new(uri.request_uri, 'Content-Type' => 'application/json', 'Connection' => 'close')
    request.body = payload.to_json

    response = http.request(request)
    [response.code.to_i, response.body]
  rescue Net::ReadTimeout, Net::OpenTimeout => e
    @last_error = "#{model}: #{e.class}"
    Rails.logger.warn("[GeminiService] Timeout em #{model}: #{e.class}")
    [504, e.message]
  end

  def discover_flash_models(api_key)
    Rails.cache.fetch('gemini_discovered_flash_models', expires_in: 1.hour) do
      uri = URI("#{BASE_URL}?key=#{api_key}")
      http = build_http(uri, read_timeout: 15)
      response = http.request(Net::HTTP::Get.new(uri.request_uri))
      next [] unless response.is_a?(Net::HTTPSuccess)

      models = JSON.parse(response.body)['models'] || []
      flash_names = models.select do |m|
        name = m['name'].to_s.downcase
        methods = m['supportedGenerationMethods'] || []
        name.include?('flash') &&
          %w[image audio tts robotics computer 2.0 1.5].none? { |excluded| name.include?(excluded) } &&
          methods.include?('generateContent')
      end.map { |m| m['name'].sub('models/', '') }

      flash_names.sort_by do |name|
        score = 10
        score -= 3 if name.include?('2.5')
        score -= 2 if name.include?('3.')
        score += 2 if name.include?('lite')
        score += 2 if name.include?('preview') || name.include?('exp')
        score
      end
    end
  rescue StandardError
    []
  end

  def build_http(uri, read_timeout: 55)
    http = Net::HTTP.new(uri.host, uri.port)
    http.ipaddr = resolve_ipv4(uri.host)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_NONE if Gem.win_platform?
    http.open_timeout = 10
    http.read_timeout = read_timeout
    http
  end

  def resolve_ipv4(host)
    Resolv::DNS.open do |dns|
      record = dns.getresource(host, Resolv::DNS::Resource::IN::A)
      record.address.to_s
    end
  rescue StandardError
    nil
  end

  def save_narrative(text)
    @round.update!(narrative: text)
    text
  rescue ActiveRecord::RecordInvalid
    @round.update_column(:narrative, text)
    text
  end
end