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
            'header_section_level' => 1,
            'parent_id' => nil,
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
            'header_section_level' => 1,
            'parent_id' => nil,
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

    context 'sections placed after the same champ' do
      let(:calls) do
        [
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -1, 'after_stable_id' => 1, 'libelle' => 'Identité', 'header_section_level' => 1 } } },
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -2, 'after_stable_id' => 1, 'libelle' => 'Vous', 'header_section_level' => 1 } } },
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -3, 'after_stable_id' => nil, 'libelle' => 'Début', 'header_section_level' => 1 } } },
          { name: rule, arguments: { 'add' => { 'generated_stable_id' => -4, 'after_stable_id' => nil, 'libelle' => 'Préambule', 'header_section_level' => 1 } } },
        ]
      end

      it 'keeps the first section for each position' do
        expect(tool_calls.map { it[:payload]['generated_stable_id'] }).to eq([-1, -3])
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

  describe 'allowed positions' do
    let(:public_type_de_champs) do
      [
        { type: :text, stable_id: 1, libelle: 'nom' },
        { type: :text, stable_id: 2, libelle: 'prenom' },
        { type: :text, stable_id: 3, libelle: 'email' },
        { type: :header_section, stable_id: 4, libelle: 'Projet' },
        { type: :text, stable_id: 5, libelle: 'titre' },
        { type: :text, stable_id: 6, libelle: 'objet' },
        { type: :text, stable_id: 7, libelle: 'montant' },
      ]
    end
    let(:service) { described_class.new }
    let(:messages) { service.send(:propose_messages_for_procedure, procedure.draft_revision) }

    it 'gives the model the places a version computes them for' do
      service.prompt = LLM::Prompt.load(rule, 'v2')

      expect(messages.last[:content]).to include('nouvelle section : [null]', 'sous-section, de niveau plus profond que le titre qu\'elle suit : [4]')
    end

    it 'offers no subsection under a title of the deepest level' do
      schema = [{ type: 'header_section', stable_id: 4, header_section_level: 3 }] + [5, 6, 7].map { { type: 'text', stable_id: it } }

      expect(service.send(:allowed_positions, schema)).to eq([[], []])
      expect(service.send(:allowed_positions, schema.map { it.merge(header_section_level: 2) })).to eq([[], [4]])
    end

    it 'leaves them out of a version that does not use them' do
      expect(messages.map { it[:content] }.join).not_to include('POSITIONS AUTORISÉES')
    end
  end
end
