# frozen_string_literal: true

module Types::Champs
  class DossierLinkChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:dossier_link]} »."
    implements Types::ChampType

    field :dossier, Types::DossierType, "Dossier lié. Nul si aucun dossier n’est lié, ou si le dossier lié est en brouillon ou supprimé. Si le jeton n’a pas accès à la démarche du dossier lié, le champ est nul et la réponse contient une erreur `unauthorized`.", null: true

    def dossier
      if object.value.present?
        dataloader.with(Sources::RecordById, Dossier.visible_by_administration.includes(revision: :procedure)).load(object.value)
      end
    end
  end
end
