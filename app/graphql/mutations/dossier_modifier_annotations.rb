# frozen_string_literal: true

module Mutations
  class DossierModifierAnnotations < Mutations::BaseMutation
    description "Modifier les annotations privées."

    class AnnotationValueInput < Types::BaseInputObject
      description "Nouvelle valeur d’une annotation : renseignez le seul argument qui correspond au type de l’annotation."

      one_of
      argument :text, String, "Modifier la valeur d’un champ texte", required: false
      argument :textarea, String, "Modifier la valeur d’un champ texte long", required: false
      argument :email, String, "Modifier la valeur d’un champ adresse électronique", required: false
      argument :checkbox, Boolean, "Modifier la valeur d’un champ case à cocher", required: false
      argument :yes_no, Boolean, "Modifier la valeur d’un champ Oui/Non", required: false
      argument :date, GraphQL::Types::ISO8601Date, "Modifier la valeur d’un champ date", required: false
      argument :datetime, GraphQL::Types::ISO8601DateTime, "Modifier la valeur d’un champ date et heure", required: false
      argument :integer_number, Int, "Modifier la valeur d’un champ nombre entier", required: false
      argument :decimal_number, Float, "Modifier la valeur d’un champ nombre décimal", required: false
      argument :drop_down_list, String, "Modifier la sélection d’un champ choix simple", required: false
      argument :multiple_drop_down_list, [String], "Modifier la sélection d’un champ choix multiple", required: false
      argument :dossier_link, String, "Modifier la valeur d'un champ lien vers un dossier", required: false
      argument :phone, String, "Modifier la valeur d’un champ téléphone", required: false
      argument :iban, String, "Modifier la valeur d’un champ IBAN", required: false
      argument :formatted, String, "Modifier la valeur d’un champ à format prédéfini", required: false
      argument :civilite, Types::Civilite, "Modifier la valeur d’un champ civilité", required: false
      argument :pays, String, "Modifier la valeur d’un champ pays (code ISO 3166-1 alpha-2 ou nom)", required: false
      argument :regions, String, "Modifier la valeur d’un champ région (code INSEE ou nom)", required: false
      argument :departements, String, "Modifier la valeur d’un champ département (code INSEE ou nom)", required: false
      argument :piece_justificative, [ID], "Ajouter des pièces justificatives à un champ pièce justificative (identifiants signés de blobs, créés via la mutation createDirectUpload)", required: false
      argument :repetition, Int, "Ajouter des repetitions à un champ répétable", required: false
    end

    class AnnotationInput < Types::BaseInputObject
      description "Annotation à modifier et sa nouvelle valeur."

      argument :id, ID, "Identifiant de l’annotation.", required: true
      argument :value, AnnotationValueInput, "Valeur de l’annotation.", required: true
    end

    argument :dossier_id, ID, "Identifiant du dossier.", required: true, loads: Types::DossierType
    argument :instructeur_id, ID, "Instructeur qui demande la modification.", required: true, loads: Types::ProfileType
    argument :annotations, [AnnotationInput], "Annotations à modifier", required: true

    field :annotations, [Types::ChampType], "Annotations modifiées. Nul en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(dossier:, instructeur:, annotations:)
      update_annotations(dossier, annotations)
    end

    def authorized_before_load?(annotations:, **args)
      annotations.flat_map { _1.value.piece_justificative || [] }.each do |blob_id|
        result = validate_blob(blob_id)
        return result unless result == true
      end
      true
    end

    def authorized?(dossier:, instructeur:, **args)
      dossier_authorized_for?(dossier, instructeur)
    end

    private

    def update_annotations(dossier, annotations)
      errors = []
      # All looked up before the first write: each write lays the champs out again.
      found = annotations.filter_map do
        champ = find_annotation(dossier, _1)
        case champ
        when :not_found
          errors << "L‘annotation \"#{_1.id}\" n’existe pas"
          nil
        when :wrong_type
          errors << "L‘annotation \"#{_1.id}\" n’est pas de type attendu"
          nil
        else
          [champ, annotation_value(_1, champ)]
        end
      end
      annotations, invalid_annotations = found
        .map { |champ, value| write_annotation(dossier, champ, value) }
        .partition { _1.repetition? || (_1.validate(:champ_value) && _1.save) }
      errors += invalid_annotations.flat_map { _1.errors.full_messages }

      { annotations:, errors: errors.presence }
    end

    def find_annotation(dossier, annotation)
      stable_id, row_id = ChampData.decode_typed_id(annotation.id)
      champ = dossier.private_champ(TypeDeChamp.public_id(stable_id, row_id))
      return :not_found if !champ.type_champ.in?(accepted_types)
      return :wrong_type if annotation_value(annotation, champ).nil?
      champ
    rescue DossierChampsConcern::ChampNotInRevisionError
      :not_found
    end

    def annotation_value(annotation, champ) = annotation.value.public_send(champ.type_champ.to_sym)

    def write_annotation(dossier, champ, value)
      if champ.repetition?
        value.times do
          dossier.repetition_add_row(champ.type_de_champ, updated_by: current_administrateur.email)
        end
        return dossier.champ(champ.public_id)
      end

      champ = dossier.champ_for_update(champ.type_de_champ, row_id: champ.row_id, updated_by: current_administrateur.email)
      case champ.type_champ
      when 'piece_justificative'
        champ.piece_justificative_file.attach(*value)
        champ.fetch_later if champ.has_async_external_data? && champ.may_fetch_later?
      when 'datetime'
        champ.value = value.iso8601(0)
      when 'multiple_drop_down_list'
        champ.value = value
      else
        champ.value = value.to_s
      end
      champ
    end

    def accepted_types
      [
        TypeDeChamp.type_champs.fetch(:text),
        TypeDeChamp.type_champs.fetch(:textarea),
        TypeDeChamp.type_champs.fetch(:email),
        TypeDeChamp.type_champs.fetch(:checkbox),
        TypeDeChamp.type_champs.fetch(:yes_no),
        TypeDeChamp.type_champs.fetch(:date),
        TypeDeChamp.type_champs.fetch(:datetime),
        TypeDeChamp.type_champs.fetch(:integer_number),
        TypeDeChamp.type_champs.fetch(:decimal_number),
        TypeDeChamp.type_champs.fetch(:drop_down_list),
        TypeDeChamp.type_champs.fetch(:multiple_drop_down_list),
        TypeDeChamp.type_champs.fetch(:dossier_link),
        TypeDeChamp.type_champs.fetch(:phone),
        TypeDeChamp.type_champs.fetch(:iban),
        TypeDeChamp.type_champs.fetch(:formatted),
        TypeDeChamp.type_champs.fetch(:civilite),
        TypeDeChamp.type_champs.fetch(:pays),
        TypeDeChamp.type_champs.fetch(:regions),
        TypeDeChamp.type_champs.fetch(:departements),
        TypeDeChamp.type_champs.fetch(:piece_justificative),
        TypeDeChamp.type_champs.fetch(:repetition),
      ]
    end
  end
end
