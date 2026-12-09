# frozen_string_literal: true

module Maintenance
  class T20261208RemoveGeneralizedFlipperFeaturesTask < MaintenanceTasks::Task
    # Flags fully enabled in production that the code no longer reads: dropping
    # them from config/initializers/flipper.rb leaves their rows in the database.
    include RunnableOnDeployConcern

    run_on_first_deploy

    OBSOLETE_FEATURES = [
      :llm_nightly_improve_procedure,
      :pre_rempli_type_de_champ,
      :session_registry,
    ].freeze

    def collection
      OBSOLETE_FEATURES
    end

    def process(feature_key)
      Flipper.remove(feature_key)
    end
  end
end
