require 'net/http'
require 'json'
require 'uri'
require 'openssl'
require 'resolv'

class GeminiService
  BASE_URL         = 'https://generativelanguage.googleapis.com/v1beta/models'.freeze
  COMBAT_MODELS    = %w[gemini-3.5-flash gemini-3.5-flash-lite].freeze
  NARRATIVE_MODELS = %w[gemini-3.5-flash-lite gemini-3.5-flash].freeze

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
    name acronym type description terrain faction_mask hyperdrive free_jump credits
    producing_time influence_ratio weight capacity groupable carriable
    armable armory shield hull laser_attack ion_attack ordnance_attack
    maneuverability speed armor_class acceleration morale siege_power
    force_power command_bonus rank
  ].freeze

  attr_reader :last_error

  def initialize(round = nil)
    @round = round || Round.current
    @last_error = nil
  end

  def ask(system_prompt:, user_prompt:, temperature: 0.7, max_output_tokens: 8192, response_mime_type: nil, response_schema: nil, disable_thinking: false, thinking_budget: nil, preferred_models: NARRATIVE_MODELS)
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
      disable_thinking: disable_thinking,
      thinking_budget: thinking_budget,
      preferred_models: preferred_models
    )
  end

  # MÉTODO 1: Exclusivo para resolver combates pendentes (Space e/ou Ground não preenchidos manualmente)
  def resolve_combats!
    return false unless @round

    current_results = Result.where(round: @round).includes(:unit, :squad, :planet, :captor, :carrier, :armament, :fleet).to_a
    if current_results.empty?
      @round.update!(combat_simulated: true)
      return true
    end

    manual_domains = compute_manual_domains_by_planet(current_results)

    # Se todos os domínios (Space e Ground) de todos os planetas já foram resolvidos manualmente (XWA/JA), não chama a IA
    if current_results.all? { |r| result_locked_by_manual_domain?(r, manual_domains) }
      @round.update!(combat_simulated: true)
      return true
    end

    if fetch_api_key.blank?
      @last_error = 'Chave da API do Gemini não configurada'
      return false
    end

    briefing = build_combat_calculation_briefing(current_results, manual_domains)

    raw_json = ask(
      system_prompt: combat_arbiter_system_prompt,
      user_prompt: "Simule os voleios completos de combate apenas para os domínios pendentes (manual_override: false) do Turno #{@round.number} até a resolução final de cada domínio (restando apenas um esquadrão vencedor por domínio, sem deixar Facilities inimigas ativas sem resolução), com base estrita nos dados abaixo:\n\n#{briefing}",
      temperature: 0.2,
      max_output_tokens: 16_384,
      response_mime_type: 'application/json',
      response_schema: COMBAT_ONLY_SCHEMA,
      disable_thinking: false,
      thinking_budget: 1536,
      preferred_models: COMBAT_MODELS
    )

    return false if raw_json.blank?

    cleaned_json = extract_json_object(raw_json)
    data = JSON.parse(cleaned_json)
    outcomes = data['combat_outcomes'] || []
    apply_ai_outcomes!(outcomes, current_results, manual_domains)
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
      disable_thinking: true,
      preferred_models: NARRATIVE_MODELS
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
    base_prompt = Setup.current&.effective_combat_prompt || Setup::DEFAULT_COMBAT_SYSTEM_PROMPT
    engine_invariants = <<~RULES.strip
      INVARIANTES OBRIGATÓRIOS DO MOTOR:
      1. `can_flee: false` -> defina SEMPRE `fled: 0` (nunca foge).
      2. Domínio `Space` só encerra quando restar apenas 1 esquadrão com unidades Space ativas (`blocked: false`): Facilities inimigas (armadas ou desarmadas) nunca podem ficar sem resolução — devem ser destruídas (`blasted: 1, shield: 0, hull: 0`), capturadas (`captured: 1, captor_id, blocked: true`) ou bloqueadas (`blocked: true`).
    RULES
    "#{base_prompt}\n\n#{engine_invariants}"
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

  # Opção A: Se qualquer unidade Space (ou Ground) de um planeta foi preenchida manualmente,
  # TODO o domínio Space (ou Ground) daquele planeta é considerado resolvido extra-tabuleiro (XWA/JA).
  def compute_manual_domains_by_planet(current_results)
    domains = Hash.new { |h, k| h[k] = { space: false, ground: false } }

    current_results.each do |res|
      next unless manual_result_filled?(res)

      terrain = normalized_terrain(res.unit)
      domains[res.planet_id][:space]  = true if terrain == 'Space'
      domains[res.planet_id][:ground] = true if terrain == 'Ground'
    end

    domains
  end

  def normalized_terrain(unit)
    t = unit&.terrain.to_s.strip
    return 'Space' if t.casecmp('Space').zero?
    return 'Ground' if t.casecmp('Ground').zero?

    t
  end

  def result_locked_by_manual_domain?(result, manual_domains)
    return true if manual_result_filled?(result)

    terrain = normalized_terrain(result.unit)
    planet_flags = manual_domains[result.planet_id]
    return planet_flags[:space] if terrain == 'Space'
    return planet_flags[:ground] if terrain == 'Ground'

    false
  end

  def apply_ai_outcomes!(outcomes, current_results, manual_domains)
    results_by_id = current_results.index_by(&:id)
    valid_squad_ids = Squad.pluck(:id)

    outcomes.each do |item|
      res = results_by_id[item['result_id'].to_i]
      next unless res

      # Blindagem total: se o domínio (Space ou Ground) deste planeta já foi jogado manualmente (XWA/JA),
      # a IA não altera absolutamente nada neste Result.
      next if result_locked_by_manual_domain?(res, manual_domains)

      attrs = {}
      qty = res.quantity.to_i

      blasted  = item['blasted'].to_i.clamp(0, qty)
      fled     = res.movable? ? item['fled'].to_i.clamp(0, qty - blasted) : 0
      captured = item['captured'].to_i.clamp(0, qty - blasted - fled)

      captor_id = item['captor_id'].present? ? item['captor_id'].to_i : nil
      captor_id = nil unless valid_squad_ids.include?(captor_id) && captor_id != res.squad_id
      captured = 0 if captor_id.nil?

      attrs[:blasted]   = blasted
      attrs[:fled]      = fled
      attrs[:captured]  = captured
      attrs[:captor_id] = captor_id
      attrs[:blocked]   = ActiveModel::Type::Boolean.new.cast(item['blocked']) unless item['blocked'].nil?

      if non_groupable_unit?(res.unit)
        max_shield = [res.shield.to_i, res.unit&.shield.to_i].max
        max_hull   = [res.hull.to_i, res.unit&.hull.to_i].max

        ai_shield = item.key?('shield') && !item['shield'].nil? ? item['shield'].to_i.clamp(0, max_shield) : res.shield.to_i
        ai_hull   = item.key?('hull') && !item['hull'].nil? ? item['hull'].to_i.clamp(0, max_hull) : res.hull.to_i

        final_blasted = blasted

        # Se shield e hull chegarem a zero (sem fuga ou captura), marca automaticamente como destruída
        if ai_shield <= 0 && ai_hull <= 0 && (fled + captured) < qty
          final_blasted = qty - fled - captured
          attrs[:blasted] = final_blasted
        end

        if final_blasted >= qty && qty > 0
          attrs[:shield] = 0
          attrs[:hull]   = 0
        else
          attrs[:shield] = ai_shield
          attrs[:hull]   = ai_hull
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

  def sanitize_html_description(html_text)
    ActionController::Base.helpers.strip_tags(html_text.to_s.gsub(/<br\s*\/?>/i, ' | ')).squish
  end

  def build_combat_calculation_briefing(current_results, manual_domains)
    lines = []

    involved_units = (current_results.map(&:unit) + current_results.map(&:armament)).compact.uniq
    lines << '=== ATRIBUTOS BASE DAS UNIDADES E ARMAMENTOS (valores 0/false/vazios omitidos) ==='
    involved_units.each do |u|
      stats = u.attributes.slice(*UNIT_STAT_COLUMNS).reject { |_, v| v.nil? || v == '' || v == 0 || v == false }
      lines << stats.to_json
    end

    current_reports = BattleReport.where(round: @round).includes(:squad).to_a
    reports_by_planet = current_reports.group_by(&:planet_id)

    legacy_reports = (reports_by_planet[nil] || []).reject { |br| br.content.blank? }
    if legacy_reports.any?
      lines << "\n=== ESTRATÉGIAS GERAIS DOS SQUADS ==="
      legacy_reports.each do |br|
        lines << "Squad ID #{br.squad_id} (#{br.squad&.name}): #{br.content}"
      end
    end

    lines << "\n=== FORÇAS E ESTRATÉGIAS POR PLANETA EM CONFLITO ==="
    current_results.group_by(&:planet).each do |planet, planet_results|
      clean_desc = sanitize_html_description(planet_results.first&.description)
      flags = manual_domains[planet&.id]
      domain_notes = []
      domain_notes << 'SPACE: RESOLVIDO MANUALMENTE (XWA/JA - NÃO ALTERAR)' if flags[:space]
      domain_notes << 'GROUND: RESOLVIDO MANUALMENTE (XWA/JA - NÃO ALTERAR)' if flags[:ground]
      domain_header = domain_notes.any? ? " | [#{domain_notes.join(' ; ')}]" : ''

      lines << "\nPlaneta: #{planet&.name} (ID #{planet&.id}) | #{clean_desc}#{domain_header}"

      planet_reports = (reports_by_planet[planet&.id] || []).reject { |br| br.content.blank? }
      if planet_reports.any?
        lines << '  Estratégias neste planeta:'
        planet_reports.each do |br|
          lines << "  * Squad ID #{br.squad_id} (#{br.squad&.name}): #{br.content}"
        end
      end

      lines << '  Unidades em combate:'
      planet_results.each do |res|
        locked_flag = result_locked_by_manual_domain?(res, manual_domains)
        fleet_desc  = res.fleet&.description.presence

        row = {
          result_id: res.id,
          squad_id: res.squad_id,
          squad: res.squad&.name,
          unit: res.unit&.name,
          acronym: res.unit&.acronym,
          type: res.unit&.type,
          terrain: normalized_terrain(res.unit),
          groupable: res.unit&.groupable?,
          can_flee: res.movable?,
          fleet_description: fleet_desc,
          armament: res.armament&.name,
          armament_acronym: res.armament&.acronym,
          quantity: res.quantity,
          current_shield: res.shield,
          max_shield: res.unit&.shield,
          current_hull: res.hull,
          max_hull: res.unit&.hull,
          level: res.level,
          carrier_result_id: res.carrier_id,
          manual_override: locked_flag
        }.compact

        if locked_flag
          row[:blasted]   = res.blasted.to_i
          row[:fled]      = res.fled.to_i
          row[:captured]  = res.captured.to_i
          row[:captor_id] = res.captor_id
          row[:blocked]   = res.blocked unless res.blocked.nil?
        elsif res.blocked?
          row[:blocked]   = true
        end
        lines << "  - #{row.to_json}"
      end
    end

    lines.join("\n")
  end

  def build_narrative_briefing
    current_results = Result.where(round: @round).includes(:unit, :squad, :planet, :captor, :fleet, :armament).to_a
    all_rounds = Round.where('id <= ?', @round.id).order(id: :asc).to_a
    all_reports = BattleReport.where('round_id <= ?', @round.id).includes(:round, :squad, :planet).order(round_id: :asc).to_a

    return '' if current_results.empty? && all_reports.empty?

    lines = []

    past_rounds = all_rounds.select { |r| r.number < @round.number }.last(3)
    reports_by_round = all_reports.group_by(&:round_id)

    if past_rounds.any?
      lines << '=== HISTÓRICO RECENTE DA CAMPANHA (CONTEXTO DE CONTINUIDADE) ==='
      past_rounds.each do |past_r|
        r_reports = (reports_by_round[past_r.id] || []).reject { |br| br.content.blank? }
        next if past_r.narrative.blank? && r_reports.empty?

        lines << "\n[Turno #{past_r.number}]"
        lines << "Crônica Oficial: #{past_r.narrative}" if past_r.narrative.present?
        r_reports.each do |br|
          planet_tag = br.planet ? " [#{br.planet.name}]" : ''
          lines << "- #{br.squad&.name}#{planet_tag}: #{br.content}"
        end
      end
    end

    lines << "\n=== EVENTOS CONSOLIDADOS DO TURNO #{@round.number} ==="

    current_reports = (reports_by_round[@round.id] || []).reject { |br| br.content.blank? }
    reports_by_planet = current_reports.group_by(&:planet_id)

    legacy_reports = reports_by_planet[nil] || []
    if legacy_reports.any?
      lines << "\n--- RELATOS GERAIS DOS COMANDANTES ---"
      legacy_reports.each do |br|
        faction_name = br.squad&.faction&.name
        header = faction_name.present? ? "#{br.squad&.name} (#{faction_name})" : br.squad&.name
        lines << "• #{header}: #{br.content}"
      end
    end

    if current_results.any?
      lines << "\n--- RESULTADOS FINAIS DOS COMBATES POR SETOR NO TURNO #{@round.number} ---"
      current_results.group_by(&:planet).each do |planet, results|
        clean_desc = sanitize_html_description(results.first&.description)
        sector_header = "Setor #{planet&.name || 'Desconhecido'}"
        sector_header += " (#{clean_desc})" if clean_desc.present?
        lines << sector_header

        planet_reports = reports_by_planet[planet&.id] || []
        if planet_reports.any?
          planet_reports.each do |br|
            faction_name = br.squad&.faction&.name
            header = faction_name.present? ? "#{br.squad&.name} (#{faction_name})" : br.squad&.name
            lines << "  * Estratégia/Relato [#{header}]: #{br.content}"
          end
        end

        results.each do |res|
          squad_name = res.squad&.name || 'Desconhecido'
          unit_name  = res.unit&.name || 'Unidade'
          unit_desc  = res.unit&.description.present? ? " (#{res.unit.description.strip})" : ''
          arm_txt    = res.armament ? " (+#{res.armament.acronym})" : ''
          fleet_desc = res.fleet&.description.present? ? " [#{res.fleet.description.strip}]" : ''
          captor_txt = res.captor ? ", captor: #{res.captor.name}" : ''
          blocked_txt = res.blocked ? ', status: BLOQUEADA/DESATIVADA' : ''
          integrity_txt = if non_groupable_unit?(res.unit) && (res.unit.shield.to_i > 0 || res.unit.hull.to_i > 0)
                            ", shield: #{res.shield.to_i}/#{res.unit.shield.to_i}, hull: #{res.hull.to_i}/#{res.unit.hull.to_i}"
                          else
                            ''
                          end

          lines << "  - [#{squad_name}] #{res.quantity}x #{unit_name}#{unit_desc}#{arm_txt}#{fleet_desc} (blasted: #{res.blasted.to_i}, fled: #{res.fled.to_i}, captured: #{res.captured.to_i}#{captor_txt}#{blocked_txt}#{integrity_txt})"
        end
      end
    end

    lines.join("\n")
  end

  def fetch_api_key
    Rails.application.credentials.dig(:gemini, :api_key) || ENV['GEMINI_API_KEY']
  end

  def request_with_resilience(api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:, thinking_budget: nil, preferred_models: NARRATIVE_MODELS)
    discovered = discover_flash_models(api_key)
    models_to_try = (Array(preferred_models) + discovered).uniq

    models_to_try.each do |model|
      # Modelos lite priorizam baixa latência e economia sem gastar tokens de raciocínio
      model_disable_thinking = model.include?('lite') ? true : disable_thinking
      model_thinking_budget  = model.include?('lite') ? nil : thinking_budget

      text = try_model(
        model: model,
        api_key: api_key,
        system_prompt: system_prompt,
        user_prompt: user_prompt,
        temperature: temperature,
        max_output_tokens: max_output_tokens,
        response_mime_type: response_mime_type,
        response_schema: response_schema,
        disable_thinking: model_disable_thinking,
        thinking_budget: model_thinking_budget
      )
      return text if text.present?
    end

    nil
  end

  def try_model(model:, api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:, thinking_budget: nil)
    use_thinking_flag = disable_thinking
    current_budget    = thinking_budget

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
        disable_thinking: use_thinking_flag,
        thinking_budget: current_budget
      )

      if status == 200
        parsed = JSON.parse(body)
        candidate = parsed.dig('candidates', 0) || {}
        finish_reason = candidate['finishReason']
        parts = candidate.dig('content', 'parts') || []
        text = parts.map { |p| p['text'] }.compact.join
        usage = parsed['usageMetadata'] || {}

        if text.present? && finish_reason != 'MAX_TOKENS'
          Rails.logger.info(
            "[GeminiService] #{model} OK (prompt: #{usage['promptTokenCount']}, thoughts: #{usage['thoughtsTokenCount'].to_i}, output: #{usage['candidatesTokenCount']})"
          )
          return text
        end

        @last_error = "#{model}: HTTP 200 incompleto (#{finish_reason || 'sem texto'})"
        Rails.logger.warn("[GeminiService] #{@last_error}")

        # Se estourou MAX_TOKENS enquanto usava thinking, repete no mesmo modelo desligando thinking
        if finish_reason == 'MAX_TOKENS' && !use_thinking_flag && attempt.zero?
          use_thinking_flag = true
          current_budget = nil
          next
        end
        break
      elsif status == 400 && (use_thinking_flag || current_budget.present?) && body.to_s.include?('thinking')
        use_thinking_flag = false
        current_budget = nil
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

  def post_to_gemini(model:, api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:, thinking_budget: nil)
    uri = URI("#{BASE_URL}/#{model}:generateContent?key=#{api_key}")
    http = build_http(uri, read_timeout: 55)

    gen_config = {
      temperature: temperature,
      maxOutputTokens: max_output_tokens
    }
    gen_config[:responseMimeType] = response_mime_type if response_mime_type.present?
    gen_config[:responseSchema]   = response_schema if response_schema.present?

    if disable_thinking
      gen_config[:thinkingConfig] = { thinkingBudget: 0 }
    elsif thinking_budget.present?
      gen_config[:thinkingConfig] = { thinkingBudget: thinking_budget.to_i }
    end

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
    cached = Rails.cache.read('gemini_discovered_flash_models_v2')
    return cached if cached.is_a?(Array) && cached.any?

    uri = URI("#{BASE_URL}?key=#{api_key}")
    http = build_http(uri, read_timeout: 15)
    response = http.request(Net::HTTP::Get.new(uri.request_uri))
    return [] unless response.is_a?(Net::HTTPSuccess)

    models = JSON.parse(response.body)['models'] || []
    flash_names = models.select do |m|
      name = m['name'].to_s.downcase
      methods = m['supportedGenerationMethods'] || []
      name.include?('flash') &&
        %w[image audio tts robotics computer 2.5 2.0 1.5].none? { |excluded| name.include?(excluded) } &&
        methods.include?('generateContent')
    end.map { |m| m['name'].sub('models/', '') }

    sorted = flash_names.sort_by do |name|
      score = 10
      score -= 4 if name.include?('3.5')
      score -= 2 if name.include?('3.')
      score += 1 if name.include?('lite')
      score += 2 if name.include?('preview') || name.include?('exp')
      score
    end

    Rails.cache.write('gemini_discovered_flash_models_v2', sorted, expires_in: 6.hours) if sorted.any?
    sorted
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