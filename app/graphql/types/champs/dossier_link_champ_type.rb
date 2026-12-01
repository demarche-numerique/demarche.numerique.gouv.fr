# frozen_string_literal: true

module Types::Champs
  class DossierLinkChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:dossier_link]} »."
    implements Types::ChampType

    field :dossier, Types::DossierType, "Dossier lié. Nul si aucun dossier n’est lié, ou si le dossier lié est en brouillon ou supprimé.", null: true

    def dossier
      if object.value.present?
        dataloader.with(Sources::RecordById, Dossier.visible_by_administration.includes(revision: :procedure)).load(object.value)
      end
    end
  end
end
