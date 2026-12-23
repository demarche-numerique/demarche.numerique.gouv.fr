# frozen_string_literal: true

module LLM
  class BaseImprover
    # Maximum fields per batch for improve_label to avoid timeout
    IMPROVE_LABEL_MAX_FIELD_BEFORE_TIMEOUT = 50

    # Characters that could potentially interfere with LLM prompts or cause security issues
    DANGEROUS_CHARS = /
      [<>{}\[\]]     # Markup characters that could be used for injections
      | [\x00-\x1F]  # Control characters (null, tab, line feed, etc.)
      | \x7F         # Delete character
    /x.freeze

    attr_writer :prompt

    def initialize(runner: nil, logger: Rails.logger)
      @runner = runner
      @logger = logger
    end

    def rule = self.class::RULE

    def prompt = @prompt ||= LLM::Prompt.load(rule)

    def tool_definition = prompt.tool

    # Returns an array of hashes suitable for LlmRuleSuggestionItem creation
    # [{ rule:, op_kind:, stable_id:, payload:, justification: }]
    def generate_for(suggestion, action: nil, user_id: nil)
      schema = sanitize_schema_for_prompt(suggestion.procedure_revision.schema_to_llm)
      batches = create_batches_for_suggestion(schema, suggestion)

      all_tool_calls = []
      total_usage = { prompt_tokens: 0, completion_tokens: 0 }

      batches.each do |batch_schema|
        messages = propose_messages_with_schema(suggestion.procedure_revision, batch_schema)

        tool_calls, token_usage = run_tools(
          messages: messages,
          tools: [tool_definition],
          procedure_id: suggestion.procedure_revision.procedure_id,
          rule: suggestion.rule,
          action:,
          user_id:
        )

        all_tool_calls.concat(tool_calls)
        token_usage = token_usage.with_indifferent_access
        total_usage[:prompt_tokens] += token_usage['prompt_tokens'].to_i
        total_usage[:completion_tokens] += token_usage['completion_tokens'].to_i
      end

      [aggregate_calls(all_tool_calls, suggestion), total_usage.with_indifferent_access]
    end

    private

    def run_tools(messages:, tools:, procedure_id: nil, rule: nil, action: nil, user_id: nil)
      return [] unless @runner

      @runner.call(messages: messages, tools: tools, procedure_id:, rule:, action:, user_id:) || []
    end

    def propose_messages(suggestion)
      propose_messages_for_procedure(suggestion.procedure_revision)
    end

    def propose_messages_for_procedure(procedure_revision)
      safe_schema = sanitize_schema_for_prompt(procedure_revision.schema_to_llm(reject: reject_schema_to_llm_scope))
      propose_messages_with_schema(procedure_revision, safe_schema)
    end

    def propose_messages_with_schema(procedure_revision, schema)
      unique_types = procedure_revision.type_de_champs.map(&:type_champ).uniq
      field_types_description = format_field_types(unique_types)

      [
        { role: 'system', content: system_prompt(procedure_revision.procedure) },
        {
          role: 'user',
          content: prompt.common.text(
            :procedure,
            schema: schema,
            procedure_description: procedure_revision.procedure.description,
            procedure_libelle: procedure_revision.procedure.libelle,
            field_types: field_types_description
          ),
        },
        { role: 'user', content: rules_prompt },
      ]
    end

    def aggregate_calls(tool_calls, suggestion)
      tdc_index = suggestion.procedure_revision.type_de_champs.index_by(&:stable_id)

      tool_calls
        .filter { |call| call[:name] == suggestion.rule }
        .filter_map do |call|
          args = call[:arguments] || {}
          build_item(args, tdc_index:)&.merge(model: call[:model])
        end
    end

    def create_batches_for_suggestion(schema, suggestion, level: 1)
      case suggestion.rule
      when LLMRuleSuggestion.rules.fetch('improve_label'),
           LLMRuleSuggestion.rules.fetch('cleaner')
        batch_by_sections(schema, suggestion, level)
      when LLMRuleSuggestion.rules.fetch('improve_structure')
        batch_by_parent_id(schema)
      else
        [schema]
      end
    end

    def batch_by_parent_id(schema)
      root_fields, _repetition_fields = schema.partition { |field| field[:parent_id].nil? }

      [root_fields]
    end

    def batch_by_sections(schema, suggestion, level)
      sections = split_by_section_level(schema, level)
      merged = merge_small_sections(sections)
      merged.flat_map { |batch| split_if_needed(batch, suggestion, level) }
    end

    private

    def split_by_section_level(schema, level)
      schema.slice_before do |field|
        field[:type] == 'header_section' && field[:header_section_level] == level
      end.to_a
    end

    def merge_small_sections(sections)
      sections.each_with_object([[]]) do |section, batches|
        if batches.last.empty? || (batches.last.size + section.size) <= IMPROVE_LABEL_MAX_FIELD_BEFORE_TIMEOUT
          batches.last.concat(section)
        else
          batches << section
        end
      end
    end

    def split_if_needed(batch, suggestion, level)
      return [batch] if batch.size <= IMPROVE_LABEL_MAX_FIELD_BEFORE_TIMEOUT

      level < 3 ? create_batches_for_suggestion(batch, suggestion, level: level + 1)
                : batch.each_slice(IMPROVE_LABEL_MAX_FIELD_BEFORE_TIMEOUT).to_a
    end

    def format_field_types(unique_types)
      common = prompt.common
      common['field_groups'].map do |group_name, types_in_group|
        present_types = types_in_group & unique_types
        next if present_types.empty?

        lines = [common.text(:field_group_line, group: group_name)]
        present_types.each do |type|
          description = common['field_types'][type]
          lines << common.text(:field_type_line, type:, description:) if description
        end
        lines.join("\n")
      end.compact.join("\n\n")
    end

    def rules_prompt = prompt.text(:rules)

    def sanitize_schema_for_prompt(schema)
      return schema unless schema.is_a?(Array)

      schema.map do |field|
        field.transform_values do |value|
          case value
          when Array
            Array(value).map { |choice| choice.is_a?(String) ? sanitize_input_to_llm(choice) : choice }
          when String
            sanitize_input_to_llm(value)
          else
            value
          end
        end
      end
    end

    def sanitize_input_to_llm(input)
      input.gsub(DANGEROUS_CHARS, '').strip
    end

    def reject_schema_to_llm_scope
      []
    end
  end
end
