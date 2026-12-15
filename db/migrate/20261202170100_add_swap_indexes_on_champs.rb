# frozen_string_literal: true

class AddSwapIndexesOnChamps < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Deux index que le swap ne peut pas construire sur place, bâtis à la main
  # hors déploiement comme le précédent — d'où if_not_exists.
  def up
    safety_assured { execute "SET statement_timeout = 0" }

    # Successeur de index_champs_on_degraded_external_state, qui porte sur id :
    # au swap il suivrait id_int4 et disparaîtrait avec elle.
    add_index :champs, :new_id, where: "external_state = 'degraded'",
              algorithm: :concurrently, if_not_exists: true,
              name: 'index_champs_on_degraded_external_state_new'

    # Index de secours : il suit id vers id_int4 au swap, pour que le retour
    # arrière restaure la clé primaire int4 par USING INDEX, sans reconstruction.
    add_index :champs, :id, unique: true, algorithm: :concurrently,
              name: 'index_champs_on_id_int4_for_rollback', if_not_exists: true
  end

  def down
    remove_index :champs, name: 'index_champs_on_id_int4_for_rollback', algorithm: :concurrently
    remove_index :champs, name: 'index_champs_on_degraded_external_state_new', algorithm: :concurrently
  end
end
