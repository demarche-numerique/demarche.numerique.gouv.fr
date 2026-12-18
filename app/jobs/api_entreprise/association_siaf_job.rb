# frozen_string_literal: true

# Retombe sur djepva : ne se parque que si SIAF et djepva sont en panne.
class APIEntreprise::AssociationSiafJob < APIEntreprise::AssociationJob
  def self.provider_down?
    APIEntreprise::AssociationAdapter.siaf_down? && APIEntreprise::AssociationAdapter.djepva_down?
  end
end
