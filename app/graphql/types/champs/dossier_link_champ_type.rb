# frozen_string_literal: true

module Types::Champs
  class DossierLinkChampType < Types::BaseObject
    description "Champ lien vers un dossier : sa valeur est le numéro du dossier lié."

    implements Types::ChampType

    field :dossier, Types::DossierType, "Le dossier lié, s’il est visible par l’administration et que le jeton donne accès à sa démarche.", null: true
    field :columns, [Types::ColumnType], <<~DESC.squish, null: false
      Les données du dossier lié, dans cet ordre : son numéro (TextColumn), sa date de dépôt (DateColumn), l’intitulé
      et le service porteur de sa démarche (TextColumn). Elles sont enregistrées au moment où le dossier
      est lié : un renommage ultérieur de la démarche ou du service n’y est pas reporté. Elles restent
      disponibles quand le dossier lié a été supprimé.
    DESC

    def dossier
      if object.value.present?
        dataloader.with(Sources::RecordById, Dossier.visible_by_administration.includes(revision: :procedure)).load(object.value)
      end
    end
  end
end
