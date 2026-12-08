# frozen_string_literal: true

class AddEtatAdministratifToEtablissements < ActiveRecord::Migration[8.1]
  def change
    add_column :etablissements, :etat_administratif, :string
    add_column :etablissements, :date_fermeture, :date
  end
end
