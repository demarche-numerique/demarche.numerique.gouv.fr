# frozen_string_literal: true

require 'rails_helper'

RSpec.describe LLM::Prompt do
  describe '.load' do
    it 'reads every rule at the default version' do
      LLM::Rule::SEQUENCE.each do |rule|
        prompt = described_class.load(rule)

        expect(prompt.version).to eq('v1')
        expect(prompt.tool.dig(:function, :name)).to eq(rule)
        expect(prompt.text(:rules)).to be_present
      end
    end
  end

  describe '.for' do
    let(:procedure) { create(:procedure) }

    it 'runs v1 of every rule while the flag of v2 is off for the procedure' do
      Flipper.enable(:llm_prompts_v2, create(:procedure))

      expect(LLM::Rule::SEQUENCE.map { described_class.for(it, procedure).version }.uniq).to eq(['v1'])
    end

    it 'runs v2 of every rule once its flag is on for the procedure' do
      Flipper.enable(:llm_prompts_v2, procedure)

      expect(LLM::Rule::SEQUENCE.map { described_class.for(it, procedure).version }.uniq).to eq(['v2'])
    end
  end

  describe '#text' do
    let(:prompt) { described_class.load('improve_label') }

    it 'fills the placeholders of a text' do
      expect(prompt.text(:context_lines, :service, value: 'DDT')).to eq('- Instruit par : DDT')
    end

    it 'refuses a placeholder left without a value' do
      expect { prompt.text(:context_lines, :service) }.to raise_error(KeyError)
    end
  end

  describe '#common' do
    it 'reads the texts shared by every rule' do
      common = described_class.load('cleaner').common

      expect(common.text(:field_type_line, type: 'email', description: 'pour les adresses')).to eq('  - email : pour les adresses')
    end
  end
end
