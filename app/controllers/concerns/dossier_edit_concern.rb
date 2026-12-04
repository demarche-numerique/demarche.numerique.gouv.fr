# frozen_string_literal: true

module DossierEditConcern
  extend ActiveSupport::Concern

  private

  def update_champ_and_compute_errors(scope:)
    public_id, attributes = champs_attributes_params(scope).to_h.first
    champ = dossier.send(:"#{scope}_champ_for_update", public_id, updated_by: current_user.email)

    if champ.referentiel? && champ.autocomplete?
      param_key = :"champs_#{scope}_attributes"
      attributes = attributes.merge(params.require(:dossier).require(param_key).require(public_id).permit(:data).to_h)
    end

    apply_champ_attributes(champ, attributes, scope:)
  end

  # Assigns the attributes to the champ and runs the update pipeline: save, timestamps,
  # external data, routing, validation. Shared by the form and the suggestions.
  # Returns whether the champ was saved.
  def apply_champ_attributes(champ, attributes, scope:)
    @updated_champ = champ
    attributes = attributes.dup
    refresh_external_data_requested = attributes.delete("refresh_external_data") == "1"

    champ.assign_attributes(attributes)
    champ_changed = champ.changed_for_autosave?
    return false if champ.type_de_champ.pre_rempli?

    saved = save_champ(champ, champ_changed, scope)

    if saved && (champ_changed || refresh_external_data_requested)
      champ.update_timestamps if scope == :private || dossier.brouillon?
      refresh_external_data(champ, refresh_requested: refresh_external_data_requested)
      scope == :public ? after_public_champ_saved(champ) : after_private_champ_saved
    end

    validate_champ(champ, saved, scope)
    saved
  end

  def save_champ(champ, champ_changed, scope)
    if scope == :public
      Dossier.no_touching { champ.save }
    else
      champ_changed && valid_annotation_value?(champ) && champ.save
    end
  end

  # An annotation is written straight to the main stream, so its value is checked
  # first. Async champs are skipped: they are validated on data fetched after the save.
  def valid_annotation_value?(champ)
    champ.has_async_external_data? || champ.validate(:champ_value)
  end

  def after_public_champ_saved(champ)
    if champ.used_by_routing_rules? && dossier.brouillon?
      @update_contact_information = true
      RoutingEngine.compute(dossier)
    end
  end

  def after_private_champ_saved
    dossier.index_search_terms_later
    DossierNotification.create_notification(dossier, :annotation_instructeur, except_instructeur: current_instructeur) if !dossier.brouillon?
  end

  def validate_champ(champ, saved, scope)
    validation_context = :"champs_#{scope}_value"
    should_validate = if scope == :public
      saved && params[:validate].present? && !champ.pending?
    else
      !champ.pending?
    end
    dossier.validate(validation_context) if should_validate
  end

  def refresh_external_data(champ, refresh_requested: false)
    if champ.has_async_external_data? || (refresh_requested && champ.france_connect?)
      reset_attrs = {}

      reset_attrs[:value] = nil if champ.france_connect?

      champ.reset_external_data!(reset_attrs)
      champ.fetch_later! if champ.may_fetch_later?
    end
  end

  # Strong attributes do not support records (indexed hash); they only support hashes with
  # static keys. We create a static hash based on the available keys.
  def champs_attributes_params(scope)
    param_key = :"champs_#{scope}_attributes"
    public_ids = params.dig(:dossier, param_key)&.keys || []

    champs_attributes = public_ids.index_with do |public_id|
      not_in_ban = params.dig(:dossier, param_key, public_id, :not_in_ban) == 'true'
      champ_permitted_attributes(scope, not_in_ban:)
    end

    params.require(:dossier).permit(param_key => champs_attributes).fetch(param_key)
  end

  def champ_permitted_attributes(scope, not_in_ban:)
    [
      :value, :value_other, :external_id, :code,
      :primary_value, :secondary_value, :piece_justificative_file,
      :code_departement, :accreditation_number, :accreditation_birthdate,
      :not_in_ban,
      *([:preview_state, :refresh_external_data] if scope == :public),
      *(not_in_ban ? [:street_address, :city_name, :country_code, :commune_code, :postal_code] : [:address]),
      value: [],
    ].compact
  end
end
