# frozen_string_literal: true

module LLM
  class StructureImprover < BaseImprover
    RULE = LLMRuleSuggestion.rules.fetch('improve_structure')

    # important: la position des champ existant est connue
    # quand on ajoute un champ, notre API interne le position en fonction du champ qui le prédède
    # il y a donc un non alignment dans nos interface a ce moment la
    # https://www.modernisation.gouv.fr/files/2021-06/avec_logique_linformation_tu_organiseras_com.pdf
    # https://www.modernisation.gouv.fr/files/Campus-de-la-transformation/Guide-kit-formulaire.pdf
    # https://www.modernisation.gouv.fr/campus-de-la-transformation-publique/catalogue-de-ressources/outil/simplifier-les-documents
    #  - https://www.modernisation.gouv.fr/files/2021-06/aller_a_lessentiel_com.pdf
    #  - https://www.modernisation.gouv.fr/files/2021-06/des_mots_simples_tu_utiliseras_com.pdf
    #  - https://www.modernisation.gouv.fr/files/2021-06/avec_logique_linformation_tu_organiseras_com.pdf
    #  - https://www.modernisation.gouv.fr/files/2021-06/lusager_tu_considereras_com.pdf
    #  - https://www.modernisation.gouv.fr/files/2021-06/la_presentation_tu_soigneras_com.pdf
    def system_prompt(_procedure) = prompt.text(:system)

    def reject_schema_to_llm_scope
      [
        :mandatory,
        :total_choices,
        :sample_choices,
        :choices_dynamic,
        :options,
      ].freeze
    end

    # Two sections cannot be placed after the same champ: keep the first one
    def aggregate_calls(tool_calls, suggestion)
      super.uniq { it[:payload]['after_stable_id'] }
    end

    def build_item(args, tdc_index: {})
      return nil unless args['add']

      data = args['add'].is_a?(Hash) ? args['add'].dup : {}
      payload = data.compact
      payload['type_champ'] = 'header_section'

      {
        op_kind: 'add',
        stable_id: nil,
        payload: payload,
        verify_status: 'review',
        justification: args['justification'].to_s.presence,
      }
    end
  end
end
