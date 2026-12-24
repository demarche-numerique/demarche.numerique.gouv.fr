# frozen_string_literal: true

class APIEntreprise::AssociationJob < APIEntreprise::Job
  def perform(etablissement_id, procedure_id)
    find_etablissement(etablissement_id)
    Sentry.set_tags(siret: etablissement.siret)
    with_adapter(adapter) do |params|
      # Adresse is already populated from SIRENE as an inlined adresse, not a hash.
      etablissement.update!(params.except("adresse"))
    end
  end

  private

  # Réévaluée à chaque exécution : retirer le flag vaut aussi pour les fetches parqués.
  def adapter
    @adapter ||= APIEntreprise::AssociationAdapter.for(procedure:, identifier: etablissement.siret.first(9), forme_juridique_code: etablissement.entreprise_forme_juridique_code)
  end

  def api_unavailable_code
    return 503 if adapter.is_a?(APIEntreprise::RNAAdapter) && APIEntreprise::AssociationAdapter.djepva_down?

    super
  end
end
