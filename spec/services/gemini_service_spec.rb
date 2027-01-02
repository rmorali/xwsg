require 'rails_helper'

RSpec.describe GeminiService, type: :service do
  let!(:round_1) { create(:round, number: 1, narrative: 'Crônica oficial do Turno 1.') }
  let!(:round_2) { create(:round, number: 2) }
  let(:service) { described_class.new(round_2) }
  let(:http_double) { instance_double(Net::HTTP) }

  before do
    allow(Rails.application.credentials).to receive(:dig).with(:gemini, :api_key).and_return('test-api-key')
    allow(Net::HTTP).to receive(:new).and_return(http_double)
    allow(http_double).to receive(:ipaddr=)
    allow(http_double).to receive(:use_ssl=)
    allow(http_double).to receive(:verify_mode=)
    allow(http_double).to receive(:open_timeout=)
    allow(http_double).to receive(:read_timeout=)
    allow(service).to receive(:sleep)
  end

  def stub_gemini_responses(structured_or_text_body)
    models_response = instance_double(Net::HTTPSuccess, body: {
      models: [
        { name: 'models/gemini-2.5-flash', supportedGenerationMethods: ['generateContent'] }
      ]
    }.to_json)
    allow(models_response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(true)

    generate_response = instance_double(Net::HTTPResponse, code: '200', body: {
      candidates: [
        { content: { parts: [{ text: structured_or_text_body }] } }
      ]
    }.to_json)

    captured = { payload: nil }
    allow(http_double).to receive(:request) do |req|
      if req.is_a?(Net::HTTP::Get)
        models_response
      else
        captured[:payload] = JSON.parse(req.body)
        generate_response
      end
    end
    captured
  end

  describe '#ask' do
    it 'sends system and user prompts with response_mime_type and response_schema' do
      captured = stub_gemini_responses('{"blasted": 2}')

      schema = { type: 'OBJECT', properties: { blasted: { type: 'INTEGER' } } }
      result = service.ask(
        system_prompt: 'Você é um árbitro tático.',
        user_prompt: 'Resolva o combate em Endor.',
        temperature: 0.2,
        max_output_tokens: 512,
        response_mime_type: 'application/json',
        response_schema: schema
      )

      expect(result).to eq('{"blasted": 2}')
      expect(captured[:payload].dig('generationConfig', 'responseMimeType')).to eq('application/json')
      expect(captured[:payload].dig('generationConfig', 'responseSchema')).to eq(
        { 'type' => 'OBJECT', 'properties' => { 'blasted' => { 'type' => 'INTEGER' } } }
      )
    end

    it 'returns nil and sets last_error when API key is missing' do
      allow(Rails.application.credentials).to receive(:dig).with(:gemini, :api_key).and_return(nil)
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with('GEMINI_API_KEY').and_return(nil)

      expect(Net::HTTP).not_to receive(:new)

      result = service.ask(system_prompt: 'Teste', user_prompt: 'Teste')
      expect(result).to be_nil
      expect(service.last_error).to eq('Chave da API do Gemini não configurada')
    end

    it 'omits thinkingConfig for lite models' do
      models_response = instance_double(Net::HTTPSuccess, body: {
        models: [
          { name: 'models/gemini-2.5-flash-lite', supportedGenerationMethods: ['generateContent'] }
        ]
      }.to_json)
      allow(models_response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(true)

      ok_response = instance_double(Net::HTTPResponse, code: '200', body: {
        candidates: [{ content: { parts: [{ text: 'OK' }] } }]
      }.to_json)

      captured_payload = nil
      allow(http_double).to receive(:request) do |req|
        if req.is_a?(Net::HTTP::Get)
          models_response
        else
          captured_payload = JSON.parse(req.body)
          ok_response
        end
      end

      result = service.ask(
        system_prompt: 'Teste',
        user_prompt: 'Teste',
        disable_thinking: true
      )

      expect(result).to eq('OK')
      expect(captured_payload['generationConfig']).not_to have_key('thinkingConfig')
    end

    it 'retries without responseSchema when API returns HTTP 400 mentioning schema' do
      models_response = instance_double(Net::HTTPSuccess, body: {
        models: [
          { name: 'models/gemini-2.5-flash', supportedGenerationMethods: ['generateContent'] }
        ]
      }.to_json)
      allow(models_response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(true)

      bad_request = instance_double(Net::HTTPResponse, code: '400', body: {
        error: { status: 'INVALID_ARGUMENT', message: 'Invalid responseSchema provided' }
      }.to_json)
      ok_response = instance_double(Net::HTTPResponse, code: '200', body: {
        candidates: [{ content: { parts: [{ text: '{"directives":[]}' }] } }]
      }.to_json)

      payloads = []
      allow(http_double).to receive(:request) do |req|
        if req.is_a?(Net::HTTP::Get)
          models_response
        else
          payloads << JSON.parse(req.body)
          payloads.size == 1 ? bad_request : ok_response
        end
      end

      result = service.ask(
        system_prompt: 'Teste',
        user_prompt: 'Teste',
        response_mime_type: 'application/json',
        response_schema: { type: 'OBJECT', properties: { directives: { type: 'ARRAY' } } }
      )

      expect(result).to eq('{"directives":[]}')
      expect(payloads.size).to eq(2)
      expect(payloads[0]['generationConfig']).to have_key('responseSchema')
      expect(payloads[1]['generationConfig']).not_to have_key('responseSchema')
      expect(payloads[1].dig('generationConfig', 'responseMimeType')).to eq('application/json')
    end
  end

  describe '#resolve_combats!' do
    let(:planet_endor) { create(:planet, name: 'Endor') }
    let(:planet_hoth)  { create(:planet, name: 'Hoth') }
    let(:imperial_squad) { create(:squad, name: 'Esquadrão Tempestade') }
    let(:rebel_squad)    { create(:squad, name: 'Aliança Rebelde') }

    let(:star_destroyer_unit) { create(:unit, name: 'Imperial Star Destroyer', acronym: 'ISD', terrain: 'Space', laser_attack: 80, shield: 150, hull: 400, groupable: false, hyperdrive: 2, free_jump: true) }
    let(:xwing_unit)          { create(:unit, name: 'X-Wing', acronym: 'X-W', terrain: 'Space', laser_attack: 20, shield: 50, hull: 20, groupable: true, hyperdrive: 1, free_jump: true) }
    let(:immobile_tie_unit)   { create(:unit, name: 'TIE Fighter', acronym: 'TIE', terrain: 'Space', laser_attack: 15, shield: 0, hull: 30, groupable: true, hyperdrive: 0) }
    let(:bunker_unit)         { create(:unit, name: 'Shield Bunker', acronym: 'BNK', type: 'Facility', terrain: 'Ground', shield: 1000, hull: 500, groupable: false) }

    let!(:endor_xwing_fleet) do
      create(:fleet, unit: xwing_unit, squad: rebel_squad, planet: planet_endor, round: round_2, quantity: 12, shield: 50, hull: 20)
    end
    let!(:endor_tie_fleet) do
      create(:fleet, unit: immobile_tie_unit, squad: imperial_squad, planet: planet_endor, round: round_2, quantity: 10, shield: 0, hull: 30)
    end
    let!(:endor_bunker_fleet) do
      create(:fleet, unit: bunker_unit, squad: rebel_squad, planet: planet_endor, round: round_2, quantity: 1, shield: 1000, hull: 500)
    end
    let!(:hoth_isd_fleet) do
      create(:fleet, unit: star_destroyer_unit, squad: imperial_squad, planet: planet_hoth, round: round_2, quantity: 1, shield: 150, hull: 400, description: 'ISD Executor')
    end

    # Domínio Space de Endor já resolvido manualmente (XWA) -> bloqueia todo o Space de Endor
    let!(:manual_endor_xwing_result) do
      create(:result, round: round_2, fleet: endor_xwing_fleet, unit: xwing_unit, squad: rebel_squad, planet: planet_endor, quantity: 12, shield: 50, hull: 20, blasted: 4, fled: 2, captured: 0, description: 'Distancia de ataque:<br><b>5km</b>')
    end
    let!(:endor_space_bystander_result) do
      create(:result, round: round_2, fleet: endor_tie_fleet, unit: immobile_tie_unit, squad: imperial_squad, planet: planet_endor, quantity: 10, shield: 0, hull: 30, blasted: 0, fled: 0, captured: 0)
    end
    # Domínio Ground de Endor continua pendente para a IA
    let!(:endor_bunker_result) do
      create(:result, round: round_2, fleet: endor_bunker_fleet, unit: bunker_unit, squad: rebel_squad, planet: planet_endor, quantity: 1, shield: 1000, hull: 500)
    end
    # Domínio Space de Hoth continua pendente para a IA
    let!(:hoth_isd_result) do
      create(:result, round: round_2, fleet: hoth_isd_fleet, unit: star_destroyer_unit, squad: imperial_squad, planet: planet_hoth, quantity: 1, shield: 150, hull: 400, description: 'Distancia de ataque:<br><b>6km</b>')
    end

    before do
      create(:battle_report, round: round_2, squad: imperial_squad, planet: planet_endor, content: 'Assalto terrestre ao bunker em Endor.')
    end

    it 'protects entire manually resolved planet domain while resolving pending Ground and other planet Space domains' do
      structured_payload = {
        combat_outcomes: [
          { result_id: manual_endor_xwing_result.id, blasted: 10, fled: 0, captured: 0, captor_id: nil, blocked: false, shield: 10, hull: 5 },
          { result_id: endor_space_bystander_result.id, blasted: 9, fled: 0, captured: 0, captor_id: nil, blocked: false, shield: 0, hull: 0 },
          { result_id: endor_bunker_result.id, blasted: 0, fled: 0, captured: 1, captor_id: imperial_squad.id, blocked: true, shield: 450, hull: 500 },
          { result_id: hoth_isd_result.id, blasted: 0, fled: 0, captured: 0, captor_id: nil, blocked: false, shield: 90, hull: 400 }
        ]
      }

      captured = stub_gemini_responses(structured_payload.to_json)

      expect(service.resolve_combats!).to be true
      expect(round_2.reload.combat_simulated?).to be true

      prompt_text = captured[:payload].dig('contents', 0, 'parts', 0, 'text')
      expect(prompt_text).to include('SPACE: RESOLVIDO MANUALMENTE (XWA/JA - NÃO ALTERAR)')
      expect(prompt_text).to include('Assalto terrestre ao bunker em Endor.')
      expect(prompt_text).to include('"manual_override":true')

      # Todo o domínio Space de Endor permanece intacto
      expect(manual_endor_xwing_result.reload.blasted).to eq(4)
      expect(manual_endor_xwing_result.fled).to eq(2)
      expect(endor_space_bystander_result.reload.blasted).to eq(0)

      # Domínio Ground de Endor foi resolvido pela IA
      endor_bunker_result.reload
      expect(endor_bunker_result.captured).to eq(1)
      expect(endor_bunker_result.captor).to eq(imperial_squad)
      expect(endor_bunker_result.blocked).to be true
      expect(endor_bunker_result.shield).to eq(450)

      # Domínio Space de Hoth foi resolvido pela IA
      hoth_isd_result.reload
      expect(hoth_isd_result.shield).to eq(90)
      expect(hoth_isd_result.hull).to eq(400)
      expect(hoth_isd_result.blasted).to eq(0)
    end

    it 'enforces fled: 0 for non-movable units and auto-blasts non-groupables when shield and hull reach 0' do
      # Remove o resultado manual de Endor para que todos os resultados sejam simulados pela IA
      manual_endor_xwing_result.update!(blasted: 0, fled: 0)

      structured_payload = {
        combat_outcomes: [
          { result_id: endor_space_bystander_result.id, blasted: 2, fled: 5, captured: 0, captor_id: nil, blocked: false, shield: 0, hull: 30 },
          { result_id: hoth_isd_result.id, blasted: 0, fled: 0, captured: 0, captor_id: nil, blocked: false, shield: 0, hull: 0 }
        ]
      }

      stub_gemini_responses(structured_payload.to_json)

      expect(service.resolve_combats!).to be true

      # TIE sem hyperdrive não pode fugir -> fled sanitizado para 0
      expect(endor_space_bystander_result.reload.blasted).to eq(2)
      expect(endor_space_bystander_result.fled).to eq(0)

      # ISD com shield 0 e hull 0 -> marcado automaticamente como blasted: 1
      expect(hoth_isd_result.reload.blasted).to eq(1)
      expect(hoth_isd_result.shield).to eq(0)
      expect(hoth_isd_result.hull).to eq(0)
    end

    it 'skips Gemini API call and marks combat_simulated when all domains are already manually resolved' do
      endor_bunker_result.update!(blasted: 1)
      hoth_isd_result.update!(blasted: 1)

      expect(Net::HTTP).not_to receive(:new)
      expect(service.resolve_combats!).to be true
      expect(round_2.reload.combat_simulated?).to be true
    end
  end

  describe '#generate_narrative! (and #generate! alias)' do
    context 'when there are no battle reports or results for the round' do
      it 'saves a default quiet-cycle message without calling the Gemini API' do
        expect(Net::HTTP).not_to receive(:new)

        result = service.generate_narrative!

        expect(result).to eq('Nenhum confronto ou movimentação relevante foi registrado nos sensores neste ciclo.')
        expect(round_2.reload.narrative).to eq('Nenhum confronto ou movimentação relevante foi registrado nos sensores neste ciclo.')
      end
    end

    context 'when battle reports and combat results exist' do
      let(:planet) { create(:planet, name: 'Endor') }
      let(:imperial_squad) { create(:squad, name: 'Esquadrão Tempestade') }
      let(:star_destroyer_unit) { create(:unit, name: 'Imperial Star Destroyer', acronym: 'ISD', shield: 150, hull: 400, groupable: false) }
      let!(:isd_fleet) { create(:fleet, unit: star_destroyer_unit, squad: imperial_squad, planet: planet, round: round_2, quantity: 1, description: 'ISD Executor') }
      let!(:isd_result) { create(:result, round: round_2, fleet: isd_fleet, unit: star_destroyer_unit, squad: imperial_squad, planet: planet, quantity: 1, shield: 90, hull: 400) }

      before do
        create(:battle_report, round: round_1, squad: imperial_squad, content: 'Frota reunida em Kuat.')
        create(:battle_report, round: round_2, squad: imperial_squad, planet: planet, content: 'Bloqueio orbital iniciado em Endor.')
      end

      it 'sends campaign history and combat outcomes and saves the plain-text narrative' do
        narrative_text = "BOLETIM HOLONET - SETOR ENDOR\n\nO ISD Executor assumiu a órbita com escudos debilitados."
        captured = stub_gemini_responses(narrative_text)

        narrative = service.generate!

        prompt_text = captured[:payload].dig('contents', 0, 'parts', 0, 'text')
        expect(prompt_text).to include('Crônica oficial do Turno 1.')
        expect(prompt_text).to include('Frota reunida em Kuat.')
        expect(prompt_text).to include('Bloqueio orbital iniciado em Endor.')
        expect(prompt_text).to include('shield: 90/150, hull: 400/400')

        expect(narrative).to eq(narrative_text)
        expect(round_2.reload.narrative).to eq(narrative_text)
      end
    end
  end
end