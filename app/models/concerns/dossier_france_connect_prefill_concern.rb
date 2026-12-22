# frozen_string_literal: true

module DossierFranceConnectPrefillConcern
  extend ActiveSupport::Concern

  def assign_for_tiers(will_be_for_tiers, identity_source: IdentityPrefillSource.new(dossier: self))
    # A dossier already saved for someone else before the procedure stopped allowing it stays so
    will_be_for_tiers &&= procedure.for_tiers_enabled? || for_tiers_in_database
    self.for_tiers = will_be_for_tiers

    return if identity_source.none?

    if will_be_for_tiers
      prefill_mandataire_from(identity_source)
      reset_individual_for_tiers
    else
      prefill_individual_from(identity_source)
    end
  end

  def prefill_individual_from(identity_source)
    case identity_source.resolved
    when :france_connect
      fc_info = identity_source.france_connect_information
      individual.assign_attributes(
        nom: fc_info.family_name,
        prenom: fc_info.given_name,
        gender: fc_info.gender == 'female' ? Individual::GENDER_FEMALE : Individual::GENDER_MALE
      )
    when :pro_connect
      pc_info = identity_source.pro_connect_information
      # ProConnect ne fournit pas de civilité : gender laissé éditable.
      individual.assign_attributes(nom: pc_info.usual_name, prenom: pc_info.given_name)
    end
  end

  def prefill_champs_from_france_connect(updated_by:)
    return if for_tiers?
    return if !france_connected_with_one_identity?

    fc_info = user.france_connect_informations.first
    return if fc_info.birthdate.blank?

    revision.public_root_type_de_champs.each do |tdc|
      next if !tdc.date?
      next if !tdc.prefill_with_france_connect_information?

      champ = champ_for_update(tdc, updated_by:)
      next if champ.value.present?

      champ.prefilling_from_france_connect_information = true
      champ.value = fc_info.birthdate.iso8601
      champ.data ||= {}
      champ.data["prefilled_from_france_connect_information"] = true
      champ.save!
    end
  end

  def reset_champs_from_france_connect(updated_by:)
    return if !for_tiers?

    revision.public_root_type_de_champs.filter { it.date? && it.prefill_with_france_connect_information? }.each do |tdc|
      champ = champ_for_update(tdc, updated_by:)
      next if !champ.prefilled_from_france_connect_information?

      champ.value = nil
      champ.data = nil
      champ.save!
    end
  end

  # The identity a dossier is bound to under FranceConnect+ replaces the names typed before:
  # the applicant's, or the mandataire's on a dossier for someone else, whose beneficiary is
  # not the person signed in. Only while the usager may still change them: from en_instruction
  # on, they are the ones the administration examines. A brouillon whose identity step is not
  # done yet is left to that step, where the usager first says whom they apply for.
  def adopt_france_connect_plus_identity!(fc_info)
    return if !procedure.for_individual? || !can_be_updated_by_user?
    return if brouillon? && identity_updated_at.nil?
    return if !fc_info.complete?(with_gender: false)

    if for_tiers?
      assign_attributes(mandataire_first_name: fc_info.given_name, mandataire_last_name: fc_info.family_name)
      return if !mandataire_first_name_changed? && !mandataire_last_name_changed?

      save!(validate: false)
    else
      individual.assign_attributes(nom: fc_info.family_name, prenom: fc_info.given_name)
      # A civility only where the procedure asks for one, and FranceConnect+ gives it
      individual.gender = Individual.from_france_connect(fc_info).gender if !procedure.no_gender? && fc_info.gender.present?
      return if !individual.changed?

      # The checks of the identity step are on what the usager types, not on a verified identity
      individual.save!(validate: false)
    end

    now = Time.zone.now
    update_columns(identity_updated_at: now, updated_at: now)
    return if !en_construction?

    emit_webhook_event(:application_updated)
    DossierNotification.create_notification(self, :dossier_modifie)
  end

  private

  def prefill_mandataire_from(identity_source)
    case identity_source.resolved
    when :france_connect
      fc_info = identity_source.france_connect_information
      self.mandataire_first_name = fc_info.given_name
      self.mandataire_last_name = fc_info.family_name
    when :pro_connect
      pc_info = identity_source.pro_connect_information
      self.mandataire_first_name = pc_info.given_name
      self.mandataire_last_name = pc_info.usual_name
    end
  end

  def reset_individual_for_tiers
    individual.assign_attributes(
      nom: nil,
      prenom: nil,
      gender: nil,
      birthdate: nil
    )
  end
end
