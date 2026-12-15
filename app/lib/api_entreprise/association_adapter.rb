# frozen_string_literal: true

# SIAF pour les démarches flaggées, djepva sinon : fondations (93xx) hors SIAF.
class APIEntreprise::AssociationAdapter
  def self.for(procedure:, identifier:, forme_juridique_code: nil)
    if siaf?(procedure:, forme_juridique_code:)
      APIEntreprise::SiafAdapter.new(identifier, procedure.id)
    else
      APIEntreprise::RNAAdapter.new(identifier, procedure.id)
    end
  end

  def self.siaf?(procedure:, forme_juridique_code: nil)
    procedure.feature_enabled?(:siaf_associations) && !fondation?(forme_juridique_code)
  end

  def self.fondation?(forme_juridique_code)
    forme_juridique_code.to_s.start_with?('93')
  end
  private_class_method :fondation?
end
