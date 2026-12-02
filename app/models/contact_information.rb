# frozen_string_literal: true

class ContactInformation < ApplicationRecord
  include ContactMeansConcern

  belongs_to :groupe_instructeur

  validates :nom, presence: { message: 'doit être renseigné' }, allow_nil: false
  validates :nom, uniqueness: { scope: :groupe_instructeur, message: 'existe déjà' }
  validates :email, strict_email: true, presence: { unless: :contact_link? }
  validates :contact_link, presence: { unless: :email? }, url: { allow_blank: true, if: :will_save_change_to_contact_link? }
  validates :telephone, phone: { possible: true, allow_blank: false }
  validates :horaires, presence: { message: 'doivent être renseignés' }, allow_nil: false
  validates :adresse, presence: { message: 'doit être renseignée' }, allow_nil: false
  validates :groupe_instructeur, presence: { message: 'doit être renseigné' }, allow_nil: false
  normalizes :email, with: -> (value) { EmailSanitizableConcern::EmailSanitizer.sanitize(value).presence }
  normalizes :contact_link, with: -> { URLValidator.normalize(it) }

  def pretty_nom
    nom
  end

  def telephone_url
    if telephone.present?
      "tel:#{telephone.gsub(/[[:blank:]]/, '')}"
    end
  end

  def organisme
  end
end
