# frozen_string_literal: true

class Individual < ApplicationRecord
  GENDER_MALE = "M."
  GENDER_FEMALE = 'Mme'

  enum :notification_method, {
    email: 'email',
    no_notification: 'no_notification',
  }

  belongs_to :dossier, optional: false

  scope :with_email_notification, -> { where(notification_method: 'email') }

  validates :dossier_id, uniqueness: true
  validates :nom, presence: true, allow_blank: false, allow_nil: false, on: :update
  validates :prenom, presence: true, allow_blank: false, allow_nil: false, on: :update
  validates :notification_method, presence: true,
                                  inclusion: { in: notification_methods.keys },
                                  if: -> { dossier.for_tiers? },
                                  on: :update

  validates :email, strict_email: true, presence: true, if: -> { dossier.for_tiers? && self.email? }, on: :update
  validate :email_different_from_mandataire, on: :update

  after_commit -> { dossier.index_search_terms_later }, if: -> { nom_previously_changed? || prenom_previously_changed? }
  after_update -> { dossier.rematch_rib_account_holders }, if: -> { saved_change_to_nom? || saved_change_to_prenom? }

  def self.from_france_connect(fc_information)
    new(
      nom: fc_information.family_name,
      prenom: fc_information.given_name,
      gender: fc_information.gender == 'female' ? GENDER_FEMALE : GENDER_MALE
    )
  end

  def unverified_email? = !email_verified_at?

  def email_different_from_mandataire
    if email.present? && email.casecmp?(dossier.user.email)
      errors.add(:email, :must_be_different_from_mandataire)
    end
  end
end
