# frozen_string_literal: true

RSpec.describe LLM::OpenAIClient do
  describe '.enabled?' do
    subject { described_class.enabled? }

    it { is_expected.to be(true) }

    context 'when LLM_ENABLED is not "enabled"' do
      before { stub_const('ENV', ENV.to_h.merge('LLM_ENABLED' => 'disabled')) }

      it { is_expected.to be(false) }
    end

    context 'when LLM_ENABLED is unset' do
      before { stub_const('ENV', ENV.to_h.except('LLM_ENABLED')) }

      it { is_expected.to be(false) }
    end
  end
end
