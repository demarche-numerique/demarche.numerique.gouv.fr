# frozen_string_literal: true

module Mutations
  class DemarcheModifierParametres < Mutations::BaseMutation
    description "Modifier les paramètres d’une démarche."

    class DeclarativeWithState < Types::BaseEnum
      description "Comportement déclaratif d’une démarche."

      value('non_declarative', "La démarche n’est pas déclarative.", value: nil)
      Procedure.declarative_with_states.each do |string_name, _|
        value(string_name,
          I18n.t("declarative_with_state/#{string_name}", scope: [:activerecord, :attributes, :procedure]),
          value: string_name)
      end
    end

    argument :demarche, Types::DemarcheDescriptorType::FindDemarcheInput, "La démarche.", required: true
    argument :title, String, "Le titre de la démarche.", required: false
    argument :description, String, "La description de la démarche.", required: false
    argument :description_target_audience, String, "Public visé par la démarche.", required: false
    argument :description_pj, String, "La description des pièces jointes demandées dans la démarche.", required: false
    argument :lien_site_web, String, "URL de la page où les usagers trouvent le lien vers la démarche.", required: false
    argument :lien_dpo, String, "URL ou adresse électronique pour contacter le délégué à la protection des données (DPO).", required: false
    argument :date_limite, GraphQL::Types::ISO8601Date, "Date limite de dépôt des dossiers.", required: false
    argument :declarative, DeclarativeWithState, "Comportement déclaratif de la démarche.", required: false

    field :demarche, Types::DemarcheDescriptorType, "Démarche modifiée. Nulle en cas d’erreur.", null: true
    field :errors, [Types::ValidationErrorType], "Erreurs qui ont empêché la mutation. Nul si elle a réussi.", null: true

    def resolve(demarche:,
      title: nil,
      description: nil,
      description_target_audience: nil,
      description_pj: nil,
      lien_site_web: nil,
      lien_dpo: nil,
      date_limite: nil,
      declarative: :unset)
      demarche_number = demarche.number.presence || ApplicationRecord.id_from_typed_id(demarche.id)
      demarche = Procedure.with_active_revision.find_by(id: demarche_number)

      if demarche.blank? || !context.authorized_demarche?(demarche)
        return { errors: ["La démarche \"#{demarche_number}\" n'existe pas ou vous n'avez pas le droit de la modifier."] }
      end

      attrs = {}
      attrs[:libelle] = title if title.present?
      attrs[:description] = description if description.present?
      attrs[:description_target_audience] = description_target_audience if description_target_audience.present?
      attrs[:description_pj] = description_pj if description_pj.present?
      attrs[:lien_site_web] = lien_site_web if lien_site_web.present?
      attrs[:lien_dpo] = lien_dpo if lien_dpo.present?

      if date_limite.present?
        if date_limite.future?
          attrs[:auto_archive_on] = date_limite
        else
          return { errors: ["La date limite doit être dans le futur."] }
        end
      end

      attrs[:declarative_with_state] = declarative unless declarative == :unset

      return { errors: ["Aucun paramètre à modifier."] } if attrs.empty?

      unless demarche.update(attrs)
        return { errors: demarche.errors.full_messages }
      end

      demarche.reload
      { demarche: }
    end
  end
end
