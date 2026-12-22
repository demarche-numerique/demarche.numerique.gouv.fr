# frozen_string_literal: true

module LLM
  class TypesImprover < BaseImprover
    RULE = LLMRuleSuggestion.rules.fetch('improve_types')

    def system_prompt(_procedure) = prompt.text(:system)

    def build_item(args, tdc_index: {})
      build_update_item(args, tdc_index) if args['update']
    end

    private

    def build_update_item(args, tdc_index)
      data = args['update']
      return unless data.is_a?(Hash)

      stable_id = data['stable_id']
      type_champ = data['type_champ']

      return if stable_id.nil? || type_champ.blank?
      return unless valid_type_champ?(type_champ)

      original_tdc = tdc_index[stable_id]
      return if original_tdc && original_tdc.type_champ == type_champ

      options = sanitize_options(type_champ, data['options'])

      payload = { 'stable_id' => stable_id, 'type_champ' => type_champ }
      payload['options'] = options if options.present?

      {
        op_kind: 'update',
        stable_id:,
        payload:,
        verify_status: 'pending',
        justification: args['justification'].presence,
      }
    end

    def valid_type_champ?(type_champ)
      TypeDeChamp.type_champs.key?(type_champ.to_s)
    end

    def sanitize_options(type_champ, options)
      return nil if options.blank? || !options.is_a?(Hash)

      allowed_keys = TypeDeChamp.find_sti_class(type_champ).option_keys
      return nil if allowed_keys.blank?

      options.slice(*allowed_keys.map(&:to_s)).presence
    end
  end
end
