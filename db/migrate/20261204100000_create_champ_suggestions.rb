# frozen_string_literal: true

class CreateChampSuggestions < ActiveRecord::Migration[8.1]
  def change
    create_table :champ_suggestions do |t|
      t.references :dossier, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :source_dossier, null: false, foreign_key: { to_table: :dossiers, on_delete: :cascade }
      t.references :procedure, null: false, index: false
      t.bigint :source_procedure_id, null: false
      t.bigint :stable_id, null: false
      t.string :type_champ, null: false
      t.bigint :source_champ_id
      t.integer :position
      t.float :score, null: false
      t.string :type, null: false
      t.jsonb :source_payload
      t.jsonb :validation_errors
      t.string :state, null: false, default: 'suggested'
      t.datetime :accepted_at
      t.string :outcome
      t.timestamps
    end

    add_index :champ_suggestions, [:dossier_id, :stable_id, :position], unique: true
    add_index :champ_suggestions, [:procedure_id, :created_at]
  end
end
