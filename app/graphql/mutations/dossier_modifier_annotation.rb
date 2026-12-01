# frozen_string_literal: true

module Mutations
  class DossierModifierAnnotation < Mutations::BaseMutation
    argument :dossier_id, ID, "Identifiant du dossier.", required: true, loads: Types::DossierType
    argument :instructeur_id, ID, "Instructeur qui demande la modification.", required: true, loads: Types::ProfileType
    argument :annotation_id, ID, "Identifiant de l’annotation.", required: true

    field :annotation, Types::ChampType, "Annotation modifiée. Nulle en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve_with_type(dossier:, annotation_id:, instructeur:, value:)
      annotation = find_annotation(dossier, annotation_id)

      if annotation.nil?
        return { errors: ["L’annotation \"#{annotation_id}\" n’existe pas"] }
      end

      if block_given?
        annotation.value = yield annotation.type_champ, value
      else
        annotation.value = value
      end

      if annotation.validate(:champ_value) && annotation.save
        { annotation: }
      else
        { errors: annotation.errors.full_messages }
      end
    end

    def authorized?(dossier:, instructeur:, **args)
      dossier_authorized_for?(dossier, instructeur)
    end

    private

    def input_type
      :text
    end

    def find_annotation(dossier, annotation_id)
      stable_id, row_id = ChampData.decode_typed_id(annotation_id)
      type_de_champ = dossier.find_type_de_champ_by_stable_id(stable_id, :private)

      return nil if type_de_champ.nil? || !type_de_champ.type_champ.in?(annotation_type_champ)
      dossier.champ_for_update(type_de_champ, row_id:, updated_by: current_administrateur.email)
    rescue DossierChampsConcern::ChampNotInRevisionError
      nil
    end

    def annotation_type_champ
      case input_type
      when :text
        [
          TypeDeChamp.type_champs.fetch(:text),
          TypeDeChamp.type_champs.fetch(:textarea),
        ]
      when :checkbox
        [
          TypeDeChamp.type_champs.fetch(:checkbox),
          TypeDeChamp.type_champs.fetch(:yes_no),
        ]
      when :date
        TypeDeChamp.type_champs.fetch(:date)
      when :datetime
        TypeDeChamp.type_champs.fetch(:datetime)
      when :integer_number
        TypeDeChamp.type_champs.fetch(:integer_number)
      when :decimal_number
        TypeDeChamp.type_champs.fetch(:decimal_number)
      when :drop_down_list
        TypeDeChamp.type_champs.fetch(:drop_down_list)
      when :dossier_link
        TypeDeChamp.type_champs.fetch(:dossier_link)
      end
    end
  end
end
