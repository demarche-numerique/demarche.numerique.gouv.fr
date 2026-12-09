# frozen_string_literal: true

module Types
  class RevisionType < Types::BaseObject
    description "Révision du formulaire d’une démarche : chaque publication de modifications crée une nouvelle révision."

    global_id_field :id, description: "Identifiant de la révision."
    field :date_creation, GraphQL::Types::ISO8601DateTime, "Date de création de la révision.", null: false, method: :created_at
    field :date_publication, GraphQL::Types::ISO8601DateTime, "Date de publication de la révision. Nulle pour une révision brouillon.", null: true, method: :published_at

    field :champ_descriptors, [Types::ChampDescriptorType], "Champs du formulaire, remplis par l’usager.", null: false
    field :annotation_descriptors, [Types::ChampDescriptorType], "Annotations privées, remplies par les instructeurs. Vide si le jeton n’a pas accès à la démarche.", null: false

    def champ_descriptors
      laid_out_revision.public_root_type_de_champs
    end

    def annotation_descriptors
      if context.authorized_demarche?(object.procedure)
        laid_out_revision.private_root_type_de_champs
      else
        []
      end
    end

    private

    def laid_out_revision = dataloader.with(Sources::LaidOutRevision).load(object)
  end
end
