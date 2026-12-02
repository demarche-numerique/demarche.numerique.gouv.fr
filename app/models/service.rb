# frozen_string_literal: true

class Service < ApplicationRecord
  include PrefillableFromServicePublicConcern
  include ContactMeansConcern

  has_many :procedures
  belongs_to :administrateur, optional: false

  scope :ordered, -> { order(nom: :asc) }

  SIRET_TEST = '00000000000000'

  enum :type_organisme, {
    administration_centrale: 'administration_centrale',
    association: 'association',
    collectivite_territoriale: 'collectivite_territoriale',
    etablissement_enseignement: 'etablissement_enseignement',
    operateur_d_etat: "operateur_d_etat",
    service_deconcentre_de_l_etat: 'service_deconcentre_de_l_etat',
    autre: 'autre',
  }

  validates :nom, presence: { message: 'doit être renseigné' }, allow_nil: false
  validates :nom, uniqueness: { scope: :administrateur, message: 'existe déjà' }
  validates :organisme, presence: { message: 'doit être renseigné' }, allow_nil: false
  validates :siret, siret: true
  validates :siret, comparison: { other_than: SIRET_TEST, message: "n’est pas valide" }, on: :update
  validates :type_organisme, presence: { message: 'doit être renseigné' }, allow_nil: false
  validates :telephone, phone: { possible: true, allow_blank: true }
  validates :faq_link, url: true, allow_blank: true, if: :will_save_change_to_faq_link?
  validates :contact_link, url: true, allow_blank: true, if: :will_save_change_to_contact_link?
  validates :horaires, presence: { message: 'doivent être renseignés' }, allow_nil: false
  validates :adresse, presence: { message: 'doit être renseignée' }, allow_nil: false
  validates :administrateur, presence: { message: 'doit être renseigné' }, allow_nil: false
  validate :at_least_one_contact

  normalizes :siret, with: -> (siret) { siret&.delete(" ") }
  normalizes :faq_link, :contact_link, with: -> { URLValidator.normalize(it) }

  def at_least_one_contact
    if email.blank? && contact_link.blank?
      errors.add(:email, :at_least_one_contact)
      errors.add(:contact_link, :at_least_one_contact)
    end
  end

  def pretty_nom
    "#{nom}, #{organisme}"
  end

  def clone_and_assign_to_administrateur(administrateur)
    service_cloned = self.dup
    service_cloned.administrateur = administrateur
    service_cloned
  end

  def telephone_url
    if telephone.present?
      "tel:#{telephone.gsub(/[[:blank:]]/, '')}"
    end
  end

  def etablissement_adresse
    etablissement_infos.fetch("adresse", nil)
  end

  def etablissement_latlng
    [etablissement_lat, etablissement_lng]
  end

  def enqueue_api_entreprise
    APIEntreprise::ServiceJob.perform_later(self.id)
  end

  def valid_siret?
    ActiveModel::Validations::SiretValidator
      .new(attributes: [:siret])
      .validate_each(self, :siret, siret)

    errors[:siret].empty?
  end
end
