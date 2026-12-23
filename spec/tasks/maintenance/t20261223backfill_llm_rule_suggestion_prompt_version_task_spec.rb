# frozen_string_literal: true

require "rails_helper"

module Maintenance
  RSpec.describe T20261223backfillLLMRuleSuggestionPromptVersionTask do
    let(:procedure) { procedures.individual }
    let!(:legacy) { create(:llm_rule_suggestion, procedure_revision: procedure.published_revision, schema_hash: 'a') }
    let!(:versioned) { create(:llm_rule_suggestion, procedure_revision: procedure.published_revision, schema_hash: 'b', prompt_version: 'v2') }

    it "records v1 on the suggestions generated before versioning, and only on them" do
      described_class.collection.each { described_class.process(it) }

      expect(legacy.reload.prompt_version).to eq('v1')
      expect(versioned.reload.prompt_version).to eq('v2')
    end
  end
end
