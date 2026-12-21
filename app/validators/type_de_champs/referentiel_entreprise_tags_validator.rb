# frozen_string_literal: true

class TypeDeChamps::ReferentielEntrepriseTagsValidator < ActiveModel::EachValidator
  def validate_each(procedure, attribute, types_de_champ)
    return if !procedure.for_individual?

    types_de_champ
      .filter { it.referentiel? && it.referentiel.is_a?(Referentiels::APIReferentiel) && it.referentiel.uses_entreprise_tags? }
      .each do |tdc|
        procedure.errors.add(attribute, :referentiel_entreprise_tag_for_individual, value: tdc.libelle, type_de_champ: tdc)
      end
  end
end
