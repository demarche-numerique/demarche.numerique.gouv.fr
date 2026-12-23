# frozen_string_literal: true

module Types
  class RevisionType < Types::BaseObject
    global_id_field :id
    field :date_creation, GraphQL::Types::ISO8601DateTime, "Date de la création.", null: false, method: :created_at
    field :date_publication, GraphQL::Types::ISO8601DateTime, "Date de la publication.", null: true, method: :published_at

    field :champ_descriptors, [Types::ChampDescriptorType], null: false
    field :annotation_descriptors, [Types::ChampDescriptorType], null: false

    def champ_descriptors
      descriptors(laid_out_revision.public_root_type_de_champs)
    end

    def annotation_descriptors
      if context.authorized_demarche?(object.procedure)
        descriptors(laid_out_revision.private_root_type_de_champs)
      else
        []
      end
    end

    private

    # graphql-ruby caches the resolved type and object together. A repetition
    # can be the same database record across revisions but have different children.
    RepetitionDescriptor = Data.define(:revision_id, :type_de_champ) do
      delegate_missing_to :type_de_champ
    end

    def descriptors(types_de_champ)
      types_de_champ.map { |tdc| tdc.repetition? ? RepetitionDescriptor.new(object.id, tdc) : tdc }
    end

    def laid_out_revision = dataloader.with(Sources::LaidOutRevision).load(object)
  end
end
