# frozen_string_literal: true

class AddChampSuggestionsBuiltAtToDossiers < ActiveRecord::Migration[8.1]
  def change
    add_column :dossiers, :champ_suggestions_built_at, :datetime
  end
end
