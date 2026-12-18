# frozen_string_literal: true

class Cron::RetryDegradedRNAChampJob < Cron::RetryDegradedExternalDataJob
  self.schedule_expression = "every 2 hours at minute 30"
  self.champ_class = Champs::RNAChamp
  self.health_provider = :djepva_association

  private

  # Une démarche flaggée reste rejouable tant que SIAF ou djepva répond.
  def provider_up?
    !APIEntreprise::AssociationAdapter.djepva_down? || !APIEntreprise::AssociationAdapter.siaf_down?
  end

  # `and`, pas `merge` : merge remplacerait les conditions de super sur les mêmes colonnes.
  def replayable_procedures
    return super if !APIEntreprise::AssociationAdapter.djepva_down?

    super.and(Procedure.siaf_associations_enabled)
  end
end
