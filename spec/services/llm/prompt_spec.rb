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
