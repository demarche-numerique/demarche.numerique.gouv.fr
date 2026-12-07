# frozen_string_literal: true

class DossierLinkValidator < ActiveModel::Validator
  LinkedDossier = Data.define(:user_id, :procedure_id, :state) do
    def brouillon? = state == Dossier.states.fetch(:brouillon)
  end

  # Pure function of (value, type_de_champ, user) so prefill screening can
  # share the lookup with the AR validation.
  # Returns an array of [error_key, details] pairs.
  def self.violations(value, type_de_champ, user:)
    linked_dossier = find_linked_dossier(value)
    error = linked_dossier ? linking_error(linked_dossier, type_de_champ, user) : :not_found

    error ? [[error, {}]] : []
  end

  def validate(champ)
    self.class.violations(champ.value, champ.type_de_champ, user: champ.dossier.user).each do |error, details|
      champ.errors.add(:value, error, **details)
    end
  end

  class << self
    private

    def find_linked_dossier(value)
      row = Dossier.joins(:revision).where(id: value).pick(:user_id, 'procedure_revisions.procedure_id', :state)
      row ||= DeletedDossier.where(dossier_id: value).pick(:user_id, :procedure_id, :state)
      LinkedDossier.new(*row) if row
    end

    # On a field limited to some procedures, ownership is checked first so the error on another
    # user's dossier tells neither its state nor its procedure. A private annotation is filled by
    # an instructeur, who must not learn which other dossiers the applicant owns: one error covers
    # both checks there.
    def linking_error(linked_dossier, type_de_champ, user)
      allowed_ids = allowed_procedure_ids(type_de_champ)
      owner_matches = allowed_ids.empty? || linked_dossier.user_id == user&.id
      procedure_matches = allowed_ids.empty? || allowed_ids.include?(linked_dossier.procedure_id)

      if type_de_champ.private? && !(owner_matches && procedure_matches)
        :not_applicant_dossier_in_allowed_procedures
      elsif !owner_matches
        :not_owned
      elsif !procedure_matches
        :not_in_allowed_procedures
      elsif linked_dossier.brouillon?
        :brouillon_not_allowed
      end
    end

    def allowed_procedure_ids(type_de_champ)
      type_de_champ.procedures_limit? ? type_de_champ.dossier_link_procedure_ids : []
    end
  end
end
