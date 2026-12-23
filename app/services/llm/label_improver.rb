# frozen_string_literal: true

module LLM
  # Orchestrates improve_label generation using tool-calling.
  class LabelImprover < BaseImprover
    RULE = LLMRuleSuggestion.rules.fetch('improve_label')

    def system_prompt(procedure = nil)
      values = procedure ? { ministries: ministries(procedure), service: service(procedure), target_audience: target_audience(procedure) }.compact_blank : {}
      return prompt.text(:system) if values.empty?

      lines = values.map { |name, value| prompt.text(:context_lines, name, value:) }
      prompt.text(:system) + prompt.text(:context, lines: lines.join("\n"))
    end

    def build_item(args, tdc_index: {})
      update = args['update'].is_a?(Hash) ? args['update'] : {}
      stable_id = update['stable_id'] || args['stable_id']
      libelle = (update['libelle'] || args['libelle']).to_s.strip
      description = (update['description'] || args['description']).to_s.strip.presence
      position = (update['position'] || args['position'])
      parent_id = (update['parent_id'] || args['parent_id'])

      return nil if filter_invalid_llm_result(stable_id, libelle, description, tdc_index)

      {
        op_kind: 'update',
        stable_id: stable_id,
        payload: { 'stable_id' => stable_id, 'libelle' => libelle, 'description' => description, 'position' => position, 'parent_id' => parent_id }.compact,
        justification: args['justification'].to_s.presence,
      }
    end

    def filter_invalid_llm_result(stable_id, libelle, description, tdc_index = {})
      return true if stable_id.blank?
      return true unless tdc_index.key?(stable_id)
      return true if libelle.blank? && description.blank?

      # Vérifier que la modification n'est pas identique à l'original
      original_tdc = tdc_index[stable_id]
      libelle_unchanged = libelle.blank? || libelle == original_tdc.libelle
      description_unchanged = description.blank? || description == original_tdc.description

      return true if libelle_unchanged && description_unchanged

      false
    end

    def target_audience(procedure)
      procedure.description_target_audience
    end

    def ministries(procedure)
      procedure.zones.filter_map { it.labels.first&.name }.join(", ")
    end

    def service(procedure)
      procedure.service&.pretty_nom
    end
  end
end
