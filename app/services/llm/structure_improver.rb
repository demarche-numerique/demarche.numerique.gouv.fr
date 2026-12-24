# frozen_string_literal: true

module LLM
  class StructureImprover < BaseImprover
    RULE = LLMRuleSuggestion.rules.fetch('improve_structure')
    VISIBLE_FIELDS_MIN = 3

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

    private

    def propose_messages_with_schema(procedure_revision, schema)
      return super unless prompt.key?(:allowed_positions)

      super + [{ role: 'user', content: allowed_positions_prompt(schema) }]
    end

    # the constraints of PRIORITÉ 1 a model cannot be trusted to count, worked out for it
    def allowed_positions_prompt(schema)
      sections, subsections = allowed_positions(schema)
      prompt.text(:allowed_positions, sections: sections.to_json, subsections: subsections.to_json)
    end

    # after which fields a title would head at least 3 always visible fields;
    # apart, those that are titles themselves, except titles of the deepest level, under which no subsection exists
    def allowed_positions(schema)
      fields = schema.map(&:with_indifferent_access)
      (0..fields.size).filter_map do |index|
        headed = fields[index..].take_while { it[:type] != 'header_section' }
        next if headed.size < VISIBLE_FIELDS_MIN || headed.first(VISIBLE_FIELDS_MIN).any? { it[:display_condition] }
        next [nil, false] if index.zero?

        previous = fields[index - 1]
        next [previous[:stable_id], false] if previous[:type] != 'header_section'
        [previous[:stable_id], true] if previous[:header_section_level].to_i < TypesDeChampEditor::HeaderSectionComponent::MAX_LEVEL
      end.partition { |_, after_a_title| !after_a_title }.map { |positions| positions.map(&:first) }
    end
  end
end
