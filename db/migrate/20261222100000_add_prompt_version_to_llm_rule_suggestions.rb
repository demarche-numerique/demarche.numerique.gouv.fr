# frozen_string_literal: true

class AddPromptVersionToLLMRuleSuggestions < ActiveRecord::Migration[8.1]
  def change
    add_column :llm_rule_suggestions, :prompt_version, :string
  end
end
