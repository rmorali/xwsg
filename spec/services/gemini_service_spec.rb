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

  describe '#ask' do
    it 'sends system and user prompts with response_mime_type and response_schema' do
      models_response = instance_double(Net::HTTPSuccess, body: {
        models: [
          { name: 'models/gemini-2.5-flash', supportedGenerationMethods: ['generateContent'] }
        ]
      }.to_json)
      allow(models_response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(true)

      generate_response = instance_double(Net::HTTPResponse, code: '200', body: {
        candidates: [
          { content: { parts: [{ text: '{"blasted": 2}' }] } }
        ]
      }.to_json)

      captured_payload = nil
      allow(http_double).to receive(:request) do |req|
        if req.is_a?(Net::HTTP::Get)
          models_response
        else
          captured_payload = JSON.parse(req.body)
          generate_response
        end
      end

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
      expect(captured_payload.dig('generationConfig', 'responseMimeType')).to eq('application/json')
      expect(captured_payload.dig('generationConfig', 'responseSchema')).to eq({ 'type' => 'OBJECT', 'properties' => { 'blasted' => { 'type' => 'INTEGER' } } })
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
  end

  describe '#resolve_combats!' do
    let(:planet) { create(:planet, name: 'Endor') }
    let(:imperial_squad) { create(:squad, name: 'Esquadrão Tempestade') }
    let(:rebel_squad) { create(:squad, name: 'Aliança Rebelde') }

    let(:star_destroyer_unit) { create(:unit, name: 'Imperial Star Destroyer', acronym: 'ISD', laser_attack: 80, shield: 150, hull: 400, groupable: false) }
    let(:xwing_unit) { create(:unit, name: 'X-Wing', acronym: 'X-W', laser_attack: 20, shield: 50, hull: 20, groupable: true) }
    let(:shipyard_unit) { create(:unit, name: 'Orbital Shipyard', acronym: 'SHP', type: 'Facility', shield: 1000, hull: 500, groupable: false) }

    let!(:isd_fleet) do
      create(:fleet, unit: star_destroyer_unit, squad: imperial_squad, planet: planet, round: round_2, quantity: 1, shield: 150, hull: 400, description: 'ISD Executor')
    end
    let!(:xwing_fleet) do
      create(:fleet, unit: xwing_unit, squad: rebel_squad, planet: planet, round: round_2, quantity: 12, shield: 50, hull: 20)
    end
    let!(:shipyard_fleet) do
      create(:fleet, unit: shipyard_unit, squad: rebel_squad, planet: planet, round: round_2, quantity: 1, shield: 1000, hull: 500)
    end

    let!(:isd_result) do
      create(:result, round: round_2, fleet: isd_fleet, unit: star_destroyer_unit, squad: imperial_squad, planet: planet, quantity: 1, shield: 150, hull: 400, description: 'Distancia de ataque:<br><b>5km</b>')
    end
    let!(:manual_xwing_result) do
      create(:result, round: round_2, fleet: xwing_fleet, unit: xwing_unit, squad: rebel_squad, planet: planet, quantity: 12, shield: 50, hull: 20, blasted: 4, fled: 2, captured: 0)
    end
    let!(:shipyard_result) do
      create(:result, round: round_2, fleet: shipyard_fleet, unit: shipyard_unit, squad: rebel_squad, planet: planet, quantity: 1, shield: 1000, hull: 500)
    end

    before do
      create(:battle_report, round: round_2, squad: imperial_squad, content: 'Bloqueio orbital iniciado em Endor.')
    end

    it 'applies AI outcomes including shield/hull only for non-groupable units and preserves manual results' do
      models_response = instance_double(Net::HTTPSuccess, body: {
        models: [
          { name: 'models/gemini-2.5-flash', supportedGenerationMethods: ['generateContent'] }
        ]
      }.to_json)
      allow(models_response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(true)

      structured_payload = {
        combat_outcomes: [
          { result_id: isd_result.id, blasted: 0, fled: 0, captured: 0, captor_id: nil, blocked: false, shield: 90, hull: 400 },
          { result_id: manual_xwing_result.id, blasted: 10, fled: 0, captured: 0, captor_id: nil, blocked: false, shield: 10, hull: 5 },
          { result_id: shipyard_result.id, blasted: 0, fled: 0, captured: 1, captor_id: imperial_squad.id, blocked: true, shield: 450, hull: 500 }
        ]
      }

      generate_response = instance_double(Net::HTTPResponse, code: '200', body: {
        candidates: [
          { content: { parts: [{ text: structured_payload.to_json }] } }
        ]
      }.to_json)

      captured_payload = nil
      allow(http_double).to receive(:request) do |req|
        if req.is_a?(Net::HTTP::Get)
          models_response
        else
          captured_payload = JSON.parse(req.body)
          generate_response
        end
      end

      expect(service.resolve_combats!).to be true
      expect(round_2.reload.combat_simulated?).to be true

      prompt_text = captured_payload.dig('contents', 0, 'parts', 0, 'text')
      expect(prompt_text).to include('Bloqueio orbital iniciado em Endor.')
      expect(prompt_text).to include('Distancia de ataque: | 5km')
      expect(prompt_text).to include('"manual_override":true')

      # ISD (não agrupável) atualizado pela IA com novos valores de shield/hull
      isd_result.reload
      expect(isd_result.shield).to eq(90)
      expect(isd_result.hull).to eq(400)
      expect(isd_result.blasted).to eq(0)

      # X-Wings manuais preservados e shield/hull inalterados por ser unidade agrupável
      manual_xwing_result.reload
      expect(manual_xwing_result.blasted).to eq(4)
      expect(manual_xwing_result.fled).to eq(2)
      expect(manual_xwing_result.shield).to eq(50)
      expect(manual_xwing_result.hull).to eq(20)

      # Facility (não agrupável) capturada, bloqueada e com shield atualizado
      shipyard_result.reload
      expect(shipyard_result.captured).to eq(1)
      expect(shipyard_result.captor).to eq(imperial_squad)
      expect(shipyard_result.blocked).to be true
      expect(shipyard_result.shield).to eq(450)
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
      let(:rebel_squad) { create(:squad, name: 'Aliança Rebelde') }
      let(:star_destroyer_unit) { create(:unit, name: 'Imperial Star Destroyer', acronym: 'ISD', shield: 150, hull: 400, groupable: false) }
      let!(:isd_fleet) { create(:fleet, unit: star_destroyer_unit, squad: imperial_squad, planet: planet, round: round_2, quantity: 1, description: 'ISD Executor') }
      let!(:isd_result) { create(:result, round: round_2, fleet: isd_fleet, unit: star_destroyer_unit, squad: imperial_squad, planet: planet, quantity: 1, shield: 90, hull: 400) }

      before do
        create(:battle_report, round: round_1, squad: imperial_squad, content: 'Frota reunida em Kuat.')
        create(:battle_report, round: round_2, squad: imperial_squad, content: 'Bloqueio orbital iniciado em Endor.')
      end

      it 'sends campaign history and combat outcomes and saves the plain-text narrative' do
        models_response = instance_double(Net::HTTPSuccess, body: {
          models: [
            { name: 'models/gemini-2.5-flash', supportedGenerationMethods: ['generateContent'] }
          ]
        }.to_json)
        allow(models_response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(true)

        narrative_text = "BOLETIM HOLONET - SETOR ENDOR\n\nO ISD Executor assumiu a órbita com escudos em 90/150."
        generate_response = instance_double(Net::HTTPResponse, code: '200', body: {
          candidates: [
            { content: { parts: [{ text: narrative_text }] } }
          ]
        }.to_json)

        captured_payload = nil
        allow(http_double).to receive(:request) do |req|
          if req.is_a?(Net::HTTP::Get)
            models_response
          else
            captured_payload = JSON.parse(req.body)
            generate_response
          end
        end

        narrative = service.generate!

        prompt_text = captured_payload.dig('contents', 0, 'parts', 0, 'text')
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