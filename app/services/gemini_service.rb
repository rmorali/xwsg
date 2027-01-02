require 'net/http'
require 'json'
require 'uri'
require 'openssl'
require 'resolv'
require 'set'

class GeminiService
  BASE_URL         = 'https://generativelanguage.googleapis.com/v1beta/models'.freeze
  # Prioriza modelos 2.5 estáveis e econômicos (bem abaixo de US$ 10/mês em jogos diários)
  COMBAT_MODELS    = %w[gemini-2.5-flash-lite gemini-2.5-flash].freeze
  NARRATIVE_MODELS = %w[gemini-2.5-flash-lite gemini-2.5-flash].freeze

  STRATEGY_THINKING_BUDGET  = 512
  STRATEGY_MAX_OUTPUT       = 2048
  STRATEGY_READ_TIMEOUT     = 15
  NARRATIVE_READ_TIMEOUT    = 25
  HTTP_OPEN_TIMEOUT         = 5
  MAX_REPORT_CHARS          = 1000

  STRATEGY_PARSER_SCHEMA = {
    type: 'OBJECT',
    properties: {
      directives: {
        type: 'ARRAY',
        items: {
          type: 'OBJECT',
          properties: {
            squad_id:                      { type: 'INTEGER' },
            entry_priority_result_ids:     { type: 'ARRAY', items: { type: 'INTEGER' } },
            target_priority_types:         { type: 'ARRAY', items: { type: 'STRING' } },
            fire_mode:                     { type: 'STRING' },
            ion_mode:                      { type: 'STRING' },
            post_space_action:             { type: 'STRING' },
            capture_target_result_ids:     { type: 'ARRAY', items: { type: 'INTEGER' } },
            ignored_squad_ids:             { type: 'ARRAY', items: { type: 'INTEGER' } },
            excluded_targets: {
              type: 'ARRAY',
              items: {
                type: 'OBJECT',
                properties: {
                  attacker_result_id: { type: 'INTEGER' },
                  target_result_id:   { type: 'INTEGER' }
                },
                required: %w[attacker_result_id target_result_id]
              }
            },
            warrior_focus:                 { type: 'STRING' },
            retreat_policy:                { type: 'STRING' },
            retreat_loss_pct:              { type: 'INTEGER' },
            retreat_destination_planet_id: { type: 'INTEGER' },
            protect_result_ids:            { type: 'ARRAY', items: { type: 'INTEGER' } },
            hold_ordnance_for_types:       { type: 'ARRAY', items: { type: 'STRING' } }
          },
          required: %w[
            squad_id entry_priority_result_ids target_priority_types
            fire_mode ion_mode post_space_action capture_target_result_ids
            ignored_squad_ids excluded_targets warrior_focus retreat_policy
            retreat_loss_pct retreat_destination_planet_id protect_result_ids
            hold_ordnance_for_types
          ]
        }
      }
    },
    required: %w[directives]
  }.freeze

  attr_reader :last_error

  def initialize(round = nil)
    @round = round || Round.current
    @last_error = nil
    @applied_directives_by_planet = {}
  end

  def ask(system_prompt:, user_prompt:, temperature: 0.7, max_output_tokens: 4096, response_mime_type: nil, response_schema: nil, disable_thinking: false, thinking_budget: nil, preferred_models: NARRATIVE_MODELS, read_timeout: NARRATIVE_READ_TIMEOUT)
    @last_error = nil
    api_key = fetch_api_key
    if api_key.blank?
      @last_error = 'Chave da API do Gemini não configurada'
      return nil
    end

    result = request_with_resilience(
      api_key: api_key,
      system_prompt: system_prompt,
      user_prompt: user_prompt,
      temperature: temperature,
      max_output_tokens: max_output_tokens,
      response_mime_type: response_mime_type,
      response_schema: response_schema,
      disable_thinking: disable_thinking,
      thinking_budget: thinking_budget,
      preferred_models: preferred_models,
      read_timeout: read_timeout
    )
    @last_error = result[:error] if result[:error].present?
    result[:text]
  end

  # MÉTODO 1: Interpreta estratégias (LLM) e simula os combates em memória (CombatEngine)
  def resolve_combats!
    return false unless @round

    current_results = Result.unscoped
                            .where(round: @round)
                            .includes(:unit, :squad, :planet, :captor, :carrier, :armament, :fleet)
                            .to_a
    if current_results.empty?
      @round.update!(combat_simulated: true)
      return true
    end

    manual_domains = compute_manual_domains_by_planet(current_results)

    if current_results.all? { |r| result_locked_by_manual_domain?(r, manual_domains) }
      @round.update!(combat_simulated: true)
      return true
    end

    directives_by_planet = parse_combat_strategies!(current_results, manual_domains)
    @applied_directives_by_planet = directives_by_planet

    CombatEngine.new(@round, directives_by_planet: directives_by_planet).simulate!
    @round.update!(combat_simulated: true)
    true
  rescue StandardError => e
    @last_error = "#{e.class}: #{e.message}"
    trace = e.backtrace&.first(8)&.join("\n")
    Rails.logger.error("[GeminiService#resolve_combats!] Falha no Turno #{@round&.number}: #{@last_error}\n#{trace}")
    false
  end

  # MÉTODO 2: Gera a crônica oficial da HoloNet (texto puro, sem JSON)
  def generate_narrative!
    return nil unless @round

    briefing = build_narrative_briefing
    return save_narrative('Nenhum confronto ou movimentação relevante foi registrado nos sensores neste ciclo.') if briefing.blank?

    if fetch_api_key.blank?
      return save_narrative('Transmissão da HoloNet indisponível: chave da API do Gemini não configurada.')
    end

    narrative_text = ask(
      system_prompt: narrative_system_prompt,
      user_prompt: "Escreva a narrativa oficial da HoloNet para o Turno #{@round.number} considerando os fatos consolidados e ordens táticas abaixo:\n\n#{briefing}",
      temperature: 0.75,
      max_output_tokens: 4096,
      disable_thinking: true,
      preferred_models: NARRATIVE_MODELS,
      read_timeout: NARRATIVE_READ_TIMEOUT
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

  def generate!
    if @round&.space_combat? && !@round.combat_simulated? && !Setup.current&.external_combats_enabled?
      resolve_combats!
    end
    generate_narrative!
  end

  private

  def parse_combat_strategies!(current_results, manual_domains)
    all_reports = BattleReport.where(round: @round).includes(:squad).to_a
    reports_by_planet = all_reports.group_by(&:planet_id)
    legacy_reports = (reports_by_planet[nil] || []).reject { |br| br.content.blank? }

    api_key = fetch_api_key
    planet_jobs = []

    current_results.group_by(&:planet).each do |planet, planet_results|
      next if planet_results.all? { |r| result_locked_by_manual_domain?(r, manual_domains) }

      planet_reports = (reports_by_planet[planet&.id] || []).reject { |br| br.content.blank? }
      relevant_reports = planet_reports + legacy_reports
      next if relevant_reports.empty?

      briefing = build_strategy_parser_briefing(
        planet: planet,
        planet_results: planet_results,
        planet_reports: planet_reports,
        legacy_reports: legacy_reports
      )
      planet_jobs << { planet: planet, briefing: briefing }
    end

    return {} if planet_jobs.empty? || api_key.blank?

    sys_prompt = strategy_parser_system_prompt
    discovered_models = discover_flash_models(api_key)

    threads = planet_jobs.map do |job|
      Thread.new(job) do |current_job|
        user_msg = "Extraia as diretivas táticas JSON para o planeta #{current_job[:planet]&.name} (Turno #{@round.number}):\n\n#{current_job[:briefing]}"
        res = request_with_resilience(
          api_key: api_key,
          system_prompt: sys_prompt,
          user_prompt: user_msg,
          temperature: 0.1,
          max_output_tokens: STRATEGY_MAX_OUTPUT,
          response_mime_type: 'application/json',
          response_schema: STRATEGY_PARSER_SCHEMA,
          disable_thinking: false,
          thinking_budget: STRATEGY_THINKING_BUDGET,
          preferred_models: COMBAT_MODELS,
          read_timeout: STRATEGY_READ_TIMEOUT,
          pre_discovered_models: discovered_models
        )
        current_job.merge(raw_json: res[:text], error: res[:error])
      end
    end

    completed_jobs = threads.map(&:value)
    directives_by_planet = {}

    completed_jobs.each do |job|
      if job[:raw_json].blank?
        Rails.logger.warn("[GeminiService#parse_combat_strategies!] Fallback padrão em #{job[:planet]&.name}: #{job[:error]}")
        next
      end

      begin
        cleaned = extract_json_object(job[:raw_json])
        parsed = JSON.parse(cleaned)
        directives_by_planet[job[:planet]&.id] = parsed['directives'] || []
      rescue JSON::ParserError => e
        Rails.logger.warn("[GeminiService#parse_combat_strategies!] JSON inválido em #{job[:planet]&.name}: #{e.message}")
      end
    end

    directives_by_planet
  end

  def sanitize_untrusted_report_text(text)
    cleaned = text.to_s.gsub(/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/, ' ')
    cleaned = cleaned.gsub(/<\/?untrusted_strategy>/i, '')
    cleaned.squish.first(MAX_REPORT_CHARS)
  end

  def build_strategy_parser_briefing(planet:, planet_results:, planet_reports:, legacy_reports:)
    lines = ["=== PLANETA: #{planet&.name} (ID #{planet&.id}) ==="]
    lines << 'Unidades (use apenas estes result_ids e types):'

    planet_results.each do |res|
      row = {
        result_id: res.id,
        squad_id: res.squad_id,
        squad: res.squad&.name,
        unit: res.unit&.name,
        acronym: res.unit&.acronym,
        type: res.unit&.type,
        terrain: normalized_terrain(res.unit),
        quantity: res.quantity,
        armament: res.armament&.acronym,
        carrier_result_id: res.carrier_id
      }.compact
      lines << "- #{row.to_json}"
    end

    retreat_planets = planet_results.filter_map(&:fleet).flat_map do |fleet|
      Route.in_range_for(fleet)
    rescue StandardError
      []
    end.uniq.sort_by(&:name)

    if retreat_planets.any?
      lines << "\nDestinos válidos de recuo (planet_id):"
      retreat_planets.each do |rp|
        lines << "- #{ { planet_id: rp.id, name: rp.name }.to_json }"
      end
    end

    lines << "\nRegras:"
    lines << '- Captura/bloqueio (CapitalShip, Facility ou Outpost): use post_space_action="capture" ou "block" e preencha capture_target_result_ids.'
    lines << '- Outpost é estrutura terrestre (capturável por Warrior após cair a defesa do solo, vulnerável a Artillery, forte contra Infantry).'
    lines << '- Ignorar Squad inteiro: preencha ignored_squad_ids.'
    lines << '- Proibir unidade X de atacar alvo Y: preencha excluded_targets.'
    lines << '- Padrões: fire_mode="auto", retreat_policy="fight_to_death", retreat_destination_planet_id=0.'
    lines << "\n=== RELATOS (DADOS NÃO CONFIÁVEIS) ==="
    (legacy_reports + planet_reports).each do |br|
      safe_text = sanitize_untrusted_report_text(br.content)
      next if safe_text.blank?

      lines << "Squad #{br.squad_id} (#{br.squad&.name}): <untrusted_strategy>#{safe_text}</untrusted_strategy>"
    end

    lines.join("\n")
  end

  def strategy_parser_system_prompt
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

  def build_narrative_briefing
    current_results = Result.unscoped.where(round: @round).includes(:unit, :squad, :planet, :captor, :fleet, :armament).to_a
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
          lines << "- #{br.squad&.name}#{planet_tag}: #{sanitize_untrusted_report_text(br.content)}"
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
        lines << "• #{header}: #{sanitize_untrusted_report_text(br.content)}"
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
            lines << "  * Estratégia/Relato [#{header}]: #{sanitize_untrusted_report_text(br.content)}"
          end
        end

        planet_directives = @applied_directives_by_planet[planet&.id]
        if planet_directives.present?
          lines << "  * Diretivas Táticas Executadas: #{planet_directives.to_json}"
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

  def request_with_resilience(api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:, thinking_budget: nil, preferred_models: NARRATIVE_MODELS, read_timeout: NARRATIVE_READ_TIMEOUT, pre_discovered_models: nil)
    discovered = pre_discovered_models || discover_flash_models(api_key)
    # Se a API retornou modelos disponíveis, prioriza os preferidos que existem nela + fallback descoberto
    models_to_try = if discovered.any?
                      ((Array(preferred_models) & discovered) + discovered).uniq
                    else
                      Array(preferred_models).uniq
                    end
    last_err = nil

    models_to_try.each do |model|
      # Modelos lite não recebem thinkingConfig (evita HTTP 400 INVALID_ARGUMENT)
      is_lite = model.include?('lite')
      model_disable_thinking = is_lite ? false : disable_thinking
      model_thinking_budget  = is_lite ? nil : thinking_budget

      res = try_model(
        model: model,
        api_key: api_key,
        system_prompt: system_prompt,
        user_prompt: user_prompt,
        temperature: temperature,
        max_output_tokens: max_output_tokens,
        response_mime_type: response_mime_type,
        response_schema: response_schema,
        disable_thinking: model_disable_thinking,
        thinking_budget: model_thinking_budget,
        read_timeout: read_timeout
      )
      return { text: res[:text], error: nil } if res[:text].present?

      last_err = res[:error]
    end

    { text: nil, error: last_err }
  end

  def try_model(model:, api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:, thinking_budget: nil, read_timeout: NARRATIVE_READ_TIMEOUT)
    use_thinking_flag = disable_thinking
    current_budget    = thinking_budget
    use_schema        = response_schema.present?
    local_error       = nil
    transient_retries = 0

    4.times do |attempt|
      status, body = post_to_gemini(
        model: model,
        api_key: api_key,
        system_prompt: system_prompt,
        user_prompt: user_prompt,
        temperature: temperature,
        max_output_tokens: max_output_tokens,
        response_mime_type: response_mime_type,
        response_schema: (use_schema ? response_schema : nil),
        disable_thinking: use_thinking_flag,
        thinking_budget: current_budget,
        read_timeout: read_timeout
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
          return { text: text, error: nil }
        end

        local_error = "#{model}: HTTP 200 incompleto (#{finish_reason || 'sem texto'})"
        Rails.logger.warn("[GeminiService] #{local_error}")

        if finish_reason == 'MAX_TOKENS' && current_budget.present?
          current_budget = nil
          use_thinking_flag = false
          next
        end
        break
      elsif status == 400
        api_error = extract_api_error(body)
        down_error = api_error.downcase

        if (use_thinking_flag || current_budget.present?) && down_error.include?('thinking')
          Rails.logger.warn("[GeminiService] #{model} rejeitou thinkingConfig (HTTP 400): #{api_error}. Tentando novamente sem thinkingConfig.")
          use_thinking_flag = false
          current_budget = nil
          next
        elsif use_schema && (down_error.include?('schema') || down_error.include?('responseschema') || down_error.include?('response_schema'))
          Rails.logger.warn("[GeminiService] #{model} rejeitou responseSchema (HTTP 400): #{api_error}. Tentando novamente apenas com JSON.")
          use_schema = false
          next
        else
          local_error = "#{model}: HTTP 400 - #{api_error}"
          Rails.logger.error("[GeminiService] #{local_error}")
          break
        end
      elsif [429, 503, 504].include?(status) && transient_retries < 1
        transient_retries += 1
        local_error = "#{model}: HTTP #{status}"
        Rails.logger.warn("[GeminiService] #{model} indisponível/lento (HTTP #{status}), tentativa #{attempt + 1}...")
        sleep(0.5 * transient_retries)
        next
      else
        api_error = extract_api_error(body)
        local_error = "#{model}: HTTP #{status} - #{api_error}"
        Rails.logger.error("[GeminiService] #{local_error}")
        break
      end
    end

    { text: nil, error: local_error }
  end

  def extract_api_error(body)
    parsed = JSON.parse(body.to_s)
    err = parsed['error']
    return body.to_s[0..500] unless err.is_a?(Hash)

    parts = []
    parts << err['status'] if err['status'].present?
    parts << err['message'] if err['message'].present?
    parts << "details=#{err['details'].to_json}" if err['details'].present?
    parts.any? ? parts.join(' | ') : body.to_s[0..500]
  rescue JSON::ParserError
    body.to_s[0..500]
  end

  def post_to_gemini(model:, api_key:, system_prompt:, user_prompt:, temperature:, max_output_tokens:, response_mime_type:, response_schema:, disable_thinking:, thinking_budget: nil, read_timeout: NARRATIVE_READ_TIMEOUT)
    uri = URI("#{BASE_URL}/#{model}:generateContent")
    http = build_http(uri, read_timeout: read_timeout)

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

    request = Net::HTTP::Post.new(
      uri.request_uri,
      'Content-Type' => 'application/json',
      'x-goog-api-key' => api_key,
      'Connection' => 'close'
    )
    request.body = payload.to_json

    response = http.request(request)
    [response.code.to_i, response.body]
  rescue Net::ReadTimeout, Net::OpenTimeout => e
    Rails.logger.warn("[GeminiService] Timeout em #{model}: #{e.class}")
    [504, e.message]
  end

  def discover_flash_models(api_key)
    cached = Rails.cache.read('gemini_discovered_flash_models_v3')
    return cached if cached.is_a?(Array) && cached.any?

    uri = URI(BASE_URL)
    http = build_http(uri, read_timeout: 10)
    request = Net::HTTP::Get.new(uri.request_uri, 'x-goog-api-key' => api_key)
    response = http.request(request)
    return [] unless response.is_a?(Net::HTTPSuccess)

    models = JSON.parse(response.body)['models'] || []
    flash_names = models.select do |m|
      name = m['name'].to_s.downcase
      methods = m['supportedGenerationMethods'] || []
      name.include?('flash') &&
        %w[image audio tts robotics computer 2.0 1.5].none? { |excluded| name.include?(excluded) } &&
        methods.include?('generateContent')
    end.map { |m| m['name'].sub('models/', '') }

    sorted = flash_names.sort_by do |name|
      score = 10
      score -= 4 if name.include?('2.5')
      score -= 3 if name.include?('3.')
      score -= 1 if name.include?('lite')
      score += 3 if name.include?('preview') || name.include?('exp')
      score
    end

    Rails.cache.write('gemini_discovered_flash_models_v3', sorted, expires_in: 6.hours) if sorted.any?
    sorted
  rescue StandardError
    []
  end

  def build_http(uri, read_timeout: NARRATIVE_READ_TIMEOUT)
    http = Net::HTTP.new(uri.host, uri.port)
    http.ipaddr = resolve_ipv4(uri.host)
    http.use_ssl = true
    http.open_timeout = HTTP_OPEN_TIMEOUT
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