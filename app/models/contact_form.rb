# frozen_string_literal: true

class ContactForm < ApplicationRecord
  attr_reader :options

  belongs_to :user, optional: true

  after_initialize :set_options
  before_save :add_default_tags

  normalizes :subject, :text, with: -> (value) { value.strip }
  normalizes :email, with: -> (value) { EmailSanitizableConcern::EmailSanitizer.sanitize(value) }

  PG_BIGINT_MAX = (2**63) - 1
  PG_BIGINT_MIN = -(2**63)

  validates :email, presence: true, strict_email: true, if: :require_email?
  validates :subject, presence: true
  validates :text, presence: true
  validates :dossier_id, numericality: {
    only_integer: true,
    greater_than_or_equal_to: PG_BIGINT_MIN,
    less_than_or_equal_to: PG_BIGINT_MAX,
  }, allow_nil: true
  validates :question_type, inclusion: { in: :valid_question_types }

  has_one_attached :piece_jointe

  TYPE_INFO = 'procedure_info'
  TYPE_PERDU = 'lost_user'
  TYPE_INSTRUCTION = 'instruction_info'
  TYPE_AMELIORATION = 'product'
  TYPE_AUTRE = 'other'

  ADMIN_TYPE_RDV = 'admin_demande_rdv'
  ADMIN_TYPE_QUESTION = 'admin_question'
  ADMIN_TYPE_SOUCIS = 'admin_soucis'
  ADMIN_TYPE_PRODUIT = 'admin_suggestion_produit'
  ADMIN_TYPE_DEMANDE_COMPTE = 'admin_demande_compte'
  ADMIN_TYPE_AUTRE = 'admin_autre'

  VALID_PUBLIC_TYPES = [TYPE_INFO, TYPE_PERDU, TYPE_INSTRUCTION, TYPE_AMELIORATION, TYPE_AUTRE].freeze
  VALID_ADMIN_TYPES = [ADMIN_TYPE_RDV, ADMIN_TYPE_QUESTION, ADMIN_TYPE_SOUCIS, ADMIN_TYPE_PRODUIT, ADMIN_TYPE_DEMANDE_COMPTE, ADMIN_TYPE_AUTRE].freeze

  # A question about the review of an application goes to its messaging, never to the support
  validates :question_type, exclusion: { in: [TYPE_INSTRUCTION].freeze }

  SELECTABLE_DOSSIERS_LIMIT = 100

  def self.default_options
    [
      [I18n.t(:question, scope: [:contact, :index, TYPE_INFO]), TYPE_INFO, I18n.t("links.common.faq.contacter_service_en_charge_url")],
      [I18n.t(:question, scope: [:contact, :index, TYPE_PERDU]), TYPE_PERDU, LISTE_DES_DEMARCHES_URL],
      [I18n.t(:question, scope: [:contact, :index, TYPE_INSTRUCTION]), TYPE_INSTRUCTION, Rails.application.routes.url_helpers.dossiers_path],
      [I18n.t(:question, scope: [:contact, :index, TYPE_AMELIORATION]), TYPE_AMELIORATION, FEATURE_UPVOTE_URL],
      [I18n.t(:question, scope: [:contact, :index, TYPE_AUTRE]), TYPE_AUTRE],
    ]
  end

  def self.admin_options
    [
      [I18n.t(:question, scope: [:contact, :admin, ADMIN_TYPE_QUESTION], app_name: Current.application_name), ADMIN_TYPE_QUESTION],
      [I18n.t(:question, scope: [:contact, :admin, ADMIN_TYPE_RDV], app_name: Current.application_name), ADMIN_TYPE_RDV],
      [I18n.t(:question, scope: [:contact, :admin, ADMIN_TYPE_SOUCIS], app_name: Current.application_name), ADMIN_TYPE_SOUCIS],
      [I18n.t(:question, scope: [:contact, :admin, ADMIN_TYPE_PRODUIT]), ADMIN_TYPE_PRODUIT],
      [I18n.t(:question, scope: [:contact, :admin, ADMIN_TYPE_DEMANDE_COMPTE]), ADMIN_TYPE_DEMANDE_COMPTE],
      [I18n.t(:question, scope: [:contact, :admin, ADMIN_TYPE_AUTRE]), ADMIN_TYPE_AUTRE],
    ]
  end

  def for_admin=(value)
    super(value)
    set_options
  end

  def create_conversation_later
    CrispCreateConversationJob.perform_later(self)
  end

  def require_email? = user.blank?

  def selectable_dossiers
    return [] if user.nil?

    @selectable_dossiers ||= begin
      dossiers = user.dossiers.visible_by_user
        .includes(procedure: :service, groupe_instructeur: :contact_information)
        .order(updated_at: :desc)
        .limit(SELECTABLE_DOSSIERS_LIMIT)
        .to_a

      prefilled = dossier_id.present? && dossiers.none? { it.id == dossier_id } ? user.dossiers.visible_by_user.find_by(id: dossier_id) : nil
      prefilled ? [prefilled, *dossiers] : dossiers
    end
  end

  private

  def add_default_tags
    self.tags = tags.push('contact form', question_type).uniq
  end

  def set_options
    @options = for_admin? ? self.class.admin_options : self.class.default_options
  end

  def valid_question_types
    for_admin ? VALID_ADMIN_TYPES : VALID_PUBLIC_TYPES
  end
end
