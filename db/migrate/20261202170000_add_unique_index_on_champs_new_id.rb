# frozen_string_literal: true

class AddUniqueIndexOnChampsNewId < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Cet index deviendra champs_pkey au swap, via ADD PRIMARY KEY USING INDEX.
  # Construit à la main hors déploiement : if_not_exists rend alors la migration
  # instantanée, et le statement_timeout levé couvre le cas où elle doit bâtir.
  def up
    safety_assured { execute "SET statement_timeout = 0" }
    add_index :champs, :new_id, unique: true, algorithm: :concurrently,
              name: 'index_champs_on_new_id', if_not_exists: true
  end

  def down
    remove_index :champs, name: 'index_champs_on_new_id', algorithm: :concurrently
  end
end
