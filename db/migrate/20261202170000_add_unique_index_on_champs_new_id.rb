# frozen_string_literal: true

class AddUniqueIndexOnChampsNewId < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Cet index deviendra champs_pkey au swap, via ADD PRIMARY KEY USING INDEX.
  # Le scan dure des heures : on lève le statement_timeout que Strong Migrations
  # plafonne à 1 h.
  def up
    safety_assured { execute "SET statement_timeout = 0" }
    add_index :champs, :new_id, unique: true, algorithm: :concurrently,
              name: 'index_champs_on_new_id'
  end

  def down
    remove_index :champs, name: 'index_champs_on_new_id', algorithm: :concurrently
  end
end
