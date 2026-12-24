# frozen_string_literal: true

module LLM
  class CleanerImprover < BaseImprover
    RULE = LLMRuleSuggestion.rules.fetch('cleaner')

    def system_prompt(_procedure) = prompt.text(:system)

    def build_item(args, tdc_index: {})
      build_destroy_item(args, tdc_index:) if args['destroy']
    end

    private

    # the model does not check display_condition by itself: the fields it protects are named for it
    def propose_messages_with_schema(procedure_revision, schema)
      conditional = schema.map(&:with_indifferent_access).filter { it[:display_condition] }.pluck(:stable_id)
      return super if conditional.empty? || !prompt.key?(:kept_fields)

      super + [{ role: 'user', content: prompt.text(:kept_fields, stable_ids: conditional.to_json) }]
    end

    def build_destroy_item(args, tdc_index:)
      data = args['destroy']
      stable_id = data.is_a?(Hash) ? data['stable_id'] : data

      return if stable_id.nil?
      return if used_as_condition_source?(stable_id, tdc_index)

      {
        op_kind: 'destroy',
        stable_id:,
        payload: { 'stable_id' => stable_id },
        verify_status: 'pending',
        justification: args['justification'].presence,
      }
    end

    def used_as_condition_source?(stable_id, tdc_index)
      tdc_index.values.any? do |tdc|
        tdc.condition&.sources&.include?(stable_id)
      end
    end

    def before_schema(procedure)
      if procedure.for_individual
        <<~TEXT.strip
          - Civilité (M./Mme)
          - Nom
          - Prénom
          - Email
        TEXT
      else
        <<~TEXT.strip
          - Email
          - SIRET

          Le SIRET a permis de récupérer automatiquement ces informations sur l'entreprise/établissement :
          - SIREN
          - Raison sociale (ou Nom + Prénom pour les entrepreneurs individuels)
          - Nom commercial
          - Enseigne
          - Forme juridique (libellé et code)
          - Code NAF et libellé d'activité
          - N° TVA intracommunautaire
          - Capital social
          - Date de création
          - État administratif (actif/fermé)
          - Code effectif entreprise
          - SIRET du siège social
          - Adresse normalisée complète de l'établissement : numéro et nom de voie, complément d'adresse, code postal, localité (commune), code INSEE de la localité
        TEXT
      end
    end
  end
end
