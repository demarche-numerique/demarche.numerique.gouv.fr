# frozen_string_literal: true

module Maintenance
  class T20261223backfillLLMRuleSuggestionPromptVersionTask < MaintenanceTasks::Task
    # Documentation: marque v1 les suggestions générées avant l'enregistrement de la version.
    # Approximatif : celles d'avant la release 2026-10-30-01 viennent de textes antérieurs à v1.

    include RunnableOnDeployConcern
    include StatementsHelpersConcern

    run_on_first_deploy

    def collection
      LLMRuleSuggestion.where(prompt_version: nil).in_batches
    end

    def process(batch)
      batch.update_all(prompt_version: 'v1')
    end
  end
end
