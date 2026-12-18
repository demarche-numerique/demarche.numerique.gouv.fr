# frozen_string_literal: true

require 'rails_helper'

RSpec.describe LLM::StructureImprover do
  let(:procedure) { create(:procedure, public_type_de_champs:, service: create(:service)) }
  let(:public_type_de_champs) do
    [
      { type: :text, stable_id: 1, libelle: 'nom' },
      { type: :text, stable_id: 2, libelle: 'prenom' },
      { type: :explication, stable_id: 3, libelle: 'explication a la fin' },
    ]
  end
  let(:rule) { LLMRuleSuggestion.rules.fetch('improve_structure') }
  let(:usage) do
    {
      prompt_tokens: 100,
      completion_tokens: 200,
    }.with_indifferent_access
  end
  let(:suggestion) { create(:llm_rule_suggestion, procedure_revision: procedure.draft_revision, rule:) }

  describe '#generate_for' do
    let(:runner) { double() }
    let(:service) { described_class.new(runner:) }
    let(:calls) { [{ name: rule, arguments: arguments }, { name: 'other_tool', arguments: { 'x' => 1 } }] }
    let(:tool_calls) do
      allow(runner).to receive(:call).with(anything).and_return([calls, usage])
      service.generate_for(suggestion).first
    end

    before do
      allow(runner).to receive(:call).with(anything).and_return([calls, usage])
    end

    context 'add_section_at_start' do
      let(:arguments) do
        {
          'add' => {
            'generated_stable_id' => -1,
            'libelle' => 'Nouveau titre de section',
            'parent_stable_id' => nil,
            'after_stable_id' => nil,
          },
        }
      end

      it 'creates an add item with correct payload' do
        expect(tool_calls.first).to include(op_kind: 'add', stable_id: nil, verify_status: 'review', justification: nil)
        expect(tool_calls.first[:payload]).to eq(arguments['add'].compact.merge('type_champ' => 'header_section'))
      end

      it 'returns 1 tool call' do
        expect(tool_calls.size).to eq(1)
      end
    end

    context 'add_section_after_field' do
      let(:arguments) do
        {
          'add' => {
            'generated_stable_id' => -2,
            'after_stable_id' => 1,
            'libelle' => 'Nouveau titre de section',
            'parent_stable_id' => nil,
          },
        }
      end

      it 'creates an add item with correct payload' do
        expect(tool_calls.first).to include(op_kind: 'add', stable_id: nil, verify_status: 'review', justification: nil)
        expect(tool_calls.first[:payload]).to eq(arguments['add'].compact.merge('type_champ' => 'header_section'))
      end

      it 'returns 1 tool call' do
        expect(tool_calls.size).to eq(1)
      end
    end

    context 'sections placed at the same place' do
      let(:calls) do
        [
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -1, 'after_stable_id' => 1, 'libelle' => 'Identité' } } },
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -2, 'after_stable_id' => 1, 'libelle' => 'Vous' } } },
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -3, 'after_stable_id' => nil, 'libelle' => 'Début' } } },
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -4, 'after_stable_id' => nil, 'libelle' => 'Préambule' } } },
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -5, 'after_stable_id' => nil, 'parent_stable_id' => 2, 'libelle' => 'Première de la section' } } },
        ]
      end

      it 'keeps the first section for each position' do
        expect(tool_calls.map { it[:payload]['generated_stable_id'] }).to eq([-1, -3, -5])
      end
    end

    context 'token usage' do
      let(:arguments) { {} } # dummy, not used

      it 'returns correct token usage' do
        _, token_usage = service.generate_for(suggestion)
        expect(token_usage).to eq(usage.with_indifferent_access)
      end
    end
  end
end
