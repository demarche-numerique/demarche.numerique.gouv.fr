# frozen_string_literal: true

class Administrateur < ApplicationRecord
  include UserFindByConcern
  include GrantsSessionLifetimeConcern
  UNUSED_ADMIN_THRESHOLD = ENV.fetch('UNUSED_ADMIN_THRESHOLD') { 6 }.to_i.months

  has_and_belongs_to_many :instructeurs
  has_many :administrateurs_procedures
  has_many :procedures, through: :administrateurs_procedures
  has_many :services
  has_many :api_tokens, inverse_of: :administrateur, dependent: :destroy
  has_many :commentaire_groupe_gestionnaires, as: :sender
  has_and_belongs_to_many :default_zones, class_name: 'Zone', join_table: 'default_zones_administrateurs'
  has_many :archives, as: :user_profile, dependent: :destroy
  has_many :exports, as: :user_profile, dependent: :destroy
  belongs_to :user
  belongs_to :groupe_gestionnaire, optional: true

  validates :user_id, uniqueness: true

  default_scope { eager_load(:user) }

  scope :inactive, -> { joins(:user).where(users: { last_sign_in_at: nil }) }
  scope :with_publiees_ou_closes, -> { joins(:procedures).where(procedures: { aasm_state: [:publiee, :close, :depubliee] }) }

  scope :unused, -> do
    joins(:user)
      .where.missing(:services)
      .left_outer_joins(:administrateurs_procedures) # needed to bypass procedure hidden default scope
      .where(administrateurs_procedures: { procedure_id: nil })
      .includes(:api_tokens)
      .where(users: { current_sign_in_at: ..UNUSED_ADMIN_THRESHOLD.ago })
      .where.not(user_id: ProConnectMigration.transferred.select(:user_id))
      .merge(APIToken.where(last_v1_authenticated_at: nil).or(APIToken.where(last_v1_authenticated_at: ..UNUSED_ADMIN_THRESHOLD.ago)))
      .merge(APIToken.where(last_v2_authenticated_at: nil).or(APIToken.where(last_v2_authenticated_at: ..UNUSED_ADMIN_THRESHOLD.ago)))
  end

  delegate :rdv_connection, to: :instructeur
  delegate :email, :active?, to: :user, allow_nil: true

  def self.find_inactive_by_token(reset_password_token)
    self.inactive.with_reset_password_token(reset_password_token)
  end

  def self.find_inactive_by_id(id)
    self.inactive.find(id)
  end

  def registration_state
    if user.active?
      'Actif'
    elsif pro_connect_required? || user.reset_password_period_valid?
      'En attente'
    else
      'Expiré'
    end
  end

  def pro_connect_required?
    return false if !ProConnectService.enabled?
    return false if Flipper.enabled?(:administrateur_pro_connect_exempted, user)

    pro_connect_required_at? || Flipper.enabled?(:pro_connect_required_for_all_administrateurs, user)
  end

  def persist_pro_connect_requirement!
    update!(pro_connect_required_at: Time.zone.now) if !pro_connect_required_at? && pro_connect_required?
  end

  def may_migrate_to_pro_connect?
    pro_connect_required? && !pro_connect_required_at? && Flipper.enabled?(:administrateur_pro_connect_migration, user)
  end

  def owns?(procedure)
    procedure.administrateurs.include?(self)
  end

  def procedure_ids_without_manager
    procedures.merge(AdministrateursProcedure.without_manager).ids
  end

  def instructeur
    user.instructeur
  end

  def can_be_deleted?
    procedures.with_discarded.not_brouillon.all? { |p| p.administrateurs.count > 1 || p.dossiers.empty? }
  end

  def merge(old_admin)
    return if old_admin.nil? || old_admin == self

    transaction do
      old_procedure_ids = old_admin.procedures.with_discarded.ids

      # v1/v2 tokens are deliberately left behind: we want their owners to
      # migrate to v3 tokens.
      # A full access token is pinned on the old admin's procedures, so it does
      # not gain access to the new admin's own procedures, and keeps following
      # their clones.
      # Tokens move before the old admin leaves its procedures: leaving one
      # drops it from the list tokens the old admin still owns.
      old_admin.api_tokens.authenticable.lock.find_each do |token|
        token.pin_procedures(old_procedure_ids) if token.full_access?
        token.transfer_recipient = nil
        self.api_tokens << token
      end

      procedures_with_new_admin, procedures_without_new_admin = old_admin
        .procedures
        .with_discarded
        .partition { |p| p.administrateurs.exists?(id) }

      procedures_with_new_admin.each do |p|
        p.administrateurs.delete(old_admin)
      end

      procedures_without_new_admin.each do |p|
        p.administrateurs << self
        p.administrateurs.delete(old_admin)
      end

      old_services = old_admin.services
      new_service_by_nom = services.index_by(&:nom)

      old_services.each do |old_service|
        corresponding_service = new_service_by_nom[old_service.nom]
        if corresponding_service.present?
          old_service.procedures.with_discarded.update_all(service_id: corresponding_service.id)
          old_service.destroy
        else
          old_service.update_column(:administrateur_id, id)
        end
      end

      instructeurs_with_new_admin, instructeurs_without_new_admin = old_admin.instructeurs
        .partition { |i| i.administrateurs.exists?(id) }

      instructeurs_with_new_admin.each do |i|
        i.administrateurs.delete(old_admin)
      end

      instructeurs_without_new_admin.each do |i|
        i.administrateurs << self
        i.administrateurs.delete(old_admin)
      end
    end
  end

  # Used when this admin replaces one who left. On top of the merge, the old
  # admin's instructeur profile hands over its review groups on the
  # transferred procedures, otherwise it would keep reading their dossiers.
  def take_over(old_admin)
    return if old_admin == self

    old_instructeur = old_admin.instructeur
    groupes = old_instructeur&.groupe_instructeurs&.where(procedure_id: old_admin.procedures.with_discarded.select(:id)).to_a || []

    transaction do
      merge(old_admin)
      groupes.each do |groupe|
        groupe.add(instructeur)
        groupe.remove(old_instructeur)
      end
    end
  end

  def zones
    procedures.includes(:zones).flat_map(&:zones).uniq
  end

  # required to display feature flags field in manager
  def features
  end

  def unread_commentaires?
    commentaire_groupe_gestionnaires.last && (commentaire_seen_at.nil? || commentaire_seen_at < commentaire_groupe_gestionnaires.last.created_at)
  end

  def mark_commentaire_as_seen
    update(commentaire_seen_at: Time.zone.now)
  end
end
