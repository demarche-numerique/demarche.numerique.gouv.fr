# frozen_string_literal: true

class User < ApplicationRecord
  # Dropping :rememberable left `remember_created_at` without a writer. Ignored
  # here first, so a running instance never selects it, and dropped in a later
  # migration.
  self.ignored_columns += [:remember_created_at]

  include BrevoBlockableConcern
  include DomainMigratableConcern
  include EmailSanitizableConcern
  include PasswordComplexityConcern
  include SessionRegistrableConcern

  enum :loged_in_with_france_connect, {
    particulier: 'particulier',
    entreprise: 'entreprise',
  }

  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable and :omniauthable
  # No `:rememberable`: Warden replays that cookie whenever a session is
  # rejected, which would make revocation and expiry fictions.
  devise :database_authenticatable, :registerable,
    :recoverable, :trackable, :validatable, :confirmable, :lockable

  # Still set by Devise's strategy from the params; it drives the session
  # cookie lifetime now instead of issuing a cookie of its own.
  attr_accessor :remember_me

  # Set when an authentication clears a pending deletion notice, so the request
  # can confirm to the user that their account is kept. Virtual, not persisted.
  attribute :kept_after_deletion_notice, :boolean, default: false

  # We should never cascade delete dossiers. In normal case we call delete_and_keep_track_dossiers
  # before deleting a user (which dissociate dossiers from the user).
  # Destroying a user with dossier is always a mistake.
  has_many :dossiers, dependent: :restrict_with_exception
  has_many :dossiers_list_personnalisations, dependent: :destroy
  has_many :targeted_user_links, dependent: :destroy
  has_many :invites, dependent: :destroy
  has_many :dossiers_invites, through: :invites, source: :dossier
  has_many :deleted_dossiers
  has_many :merge_logs, dependent: :destroy
  has_many :contact_forms, dependent: :nullify
  has_many :requested_merge_from, class_name: 'User', dependent: :nullify, inverse_of: :requested_merge_into, foreign_key: :requested_merge_into_id
  has_many :france_connect_informations, dependent: :destroy
  has_many :pro_connect_informations, dependent: :destroy

  has_one :instructeur, dependent: :destroy
  has_one :administrateur, dependent: :destroy
  has_one :gestionnaire, dependent: :destroy
  has_one :expert, dependent: :destroy
  belongs_to :requested_merge_into, class_name: 'User', optional: true

  accepts_nested_attributes_for :france_connect_informations

  default_scope { eager_load(:instructeur, :administrateur, :expert) }

  normalizes :email, with: -> (value) { EmailSanitizableConcern::EmailSanitizer.sanitize(value) }

  validate :does_not_merge_on_self, if: :requested_merge_into_id_changed?

  before_validation :remove_devise_email_format_validator
  # plug our custom validation a la devise (same options) https://github.com/heartcombo/devise/blob/main/lib/devise/models/validatable.rb#L30
  validates :email, strict_email: true, allow_blank: true, if: :devise_will_save_change_to_email?

  # Override of Devise::Models::Confirmable#send_confirmation_instructions
  def send_confirmation_instructions
    unless @raw_confirmation_token
      generate_confirmation_token!
    end

    opts = pending_reconfirmation? ? { to: unconfirmed_email } : {}

    # Make our procedure_after_confirmation available to the Mailer
    opts[:procedure_after_confirmation] = CurrentConfirmation.procedure_after_confirmation
    opts[:prefill_token] = CurrentConfirmation.prefill_token

    send_devise_notification(:confirmation_instructions, @raw_confirmation_token, opts)
  end

  # Override of Devise::Models::Recoverable#send_reset_password_instructions
  def send_reset_password_instructions
    if administrateur&.pro_connect_required?
      UserMailer.reset_password_via_pro_connect(self).deliver_later
    else
      super
    end
  end

  # Callback provided by Devise
  def after_confirmation
    update!(email_verified_at: Time.zone.now)
    link_invites!
  end

  def dossier_transfers_received_pending
    Dossier.includes(:procedure, :user, :individual, :etablissement, :demandeur_siret, transfer: { dossiers: :user })
      .where(dossier_transfer_id: DossierTransfer.for_email(email).pending)
      .order(updated_at: :desc)
  end

  def owns?(dossier)
    dossier.user_id == id
  end

  def invite?(dossier)
    invites.exists?(dossier:)
  end

  def owns_or_invite?(dossier)
    owns?(dossier) || invite?(dossier)
  end

  def invite_instructeur!
    UserMailer.invite_instructeur(self, set_reset_password_token).deliver_later
  end

  def invite_tiers!(dossier)
    token = SecureRandom.hex(10)
    self.update!(confirmation_token: token, confirmation_sent_at: Time.zone.now)
    UserMailer.invite_tiers(self, token, dossier).deliver_later
  end

  def invite_expert_and_send_avis!(avis)
    token = SecureRandom.hex(10)
    self.update!(confirmation_token: token, confirmation_sent_at: Time.zone.now)
    AvisMailer.avis_invitation_and_confirm_email(self, token, avis).deliver_later
  end

  def resend_confirmation_email!
    token = SecureRandom.hex(10)
    self.update!(confirmation_token: token, confirmation_sent_at: Time.zone.now)
    UserMailer.resend_confirmation_email(self, token).deliver_later
  end

  def invite_gestionnaire!(groupe_gestionnaire)
    if administrateur.pro_connect_required?
      UserMailer.invite_gestionnaire_via_pro_connect(self, groupe_gestionnaire).deliver_later
    else
      UserMailer.invite_gestionnaire(self, set_reset_password_token, groupe_gestionnaire).deliver_later
    end
  end

  def invite_administrateur!
    if administrateur.pro_connect_required?
      AdministrationMailer.invite_admin_via_pro_connect(self).deliver_later
    else
      AdministrationMailer.invite_admin(self, set_reset_password_token).deliver_later
    end
  end

  def remind_invitation!
    if administrateur.pro_connect_required?
      invite_administrateur!
    else
      AdministrateurMailer.activate_before_expiration(self, set_reset_password_token).deliver_later
    end
  end

  def become_administrateur!
    pro_connect_required_at = Time.zone.now if ProConnectService.enabled?
    create_administrateur!(pro_connect_required_at:)
    france_connect_informations.destroy_all
    AdminUpdateDefaultZonesJob.perform_later(administrateur)
  end

  def self.create_or_promote_to_instructeur(email, password, administrateurs: [], pro_connect: false)
    if pro_connect
      user = User
        .create_with(password: password, confirmed_at: Time.zone.now, email_verified_at: Time.zone.now)
        .find_or_create_by(email: email)
    else
      user = User
        .create_with(password: password, confirmed_at: Time.zone.now)
        .find_or_create_by(email: email)
    end

    if user.valid?
      if user.instructeur.nil?
        user.create_instructeur!
        user.france_connect_informations.destroy_all
      end

      user.instructeur.administrateurs << administrateurs
    end

    user
  end

  def self.create_or_promote_to_gestionnaire(email, password)
    user = User.create_or_promote_to_administrateur(email, password)

    if user.valid? && user.gestionnaire.nil?
      user.create_gestionnaire!
    end

    user
  end

  def self.create_or_promote_to_tiers(email, password, dossier = nil)
    # The email comes from the dossier owner and is therefore third-party data:
    # we must not pre-confirm the account, nor disrupt a pending confirmation
    # flow already in progress for an existing user.
    user = User
      .create_with(password: password)
      .find_or_create_by(email: email)

    if user.valid? && user.previously_new_record?
      user.invite_tiers!(dossier)
    end
    user
  end

  def self.create_or_promote_to_administrateur(email, password)
    user = User.create_or_promote_to_instructeur(email, password)
    user.become_administrateur! if user.valid? && user.administrateur.nil?
    user
  end

  def self.find_or_create_for_pro_connect!(email)
    user = find_by(email:)

    if user.nil?
      user = create!(email:, password: Devise.friendly_token[0, 20], confirmed_at: Time.current, email_verified_at: Time.current)
      user.after_confirmation
    elsif user.email_verified_at.nil?
      user.update!(email_verified_at: Time.current)
    end

    user
  end

  # Devise looks the account up here for the password sign in only: the old
  # address of a migrated account still leads its co-holders to it.
  def self.find_for_database_authentication(conditions)
    super || ProConnectMigration.renamed_account_for(normalize_value_for(:email, conditions[:email]))
  end

  def self.create_or_promote_to_expert(email, password)
    user = User.unscope(:eager_load)
      .create_with(password: password, confirmed_at: Time.zone.now)
      .find_or_create_by(email: email)

    if user.valid? && user.expert.nil?
      user.create_expert!
    end

    user
  end

  def active?
    last_sign_in_at.present?
  end

  # Devise Trackable calls this on every active authentication (password,
  # FranceConnect, ProConnect, remember-me, session re-auth), never on a plain
  # per-request session fetch. Clearing the pending-deletion notice here ensures
  # a returning user is never deleted without a fresh notice.
  def update_tracked_fields(request)
    super
    return if inactive_close_to_expiration_notice_sent_at.nil?

    self.inactive_close_to_expiration_notice_sent_at = nil
    self.kept_after_deletion_notice = true
  end

  def administrateur?
    administrateur.present?
  end

  def instructeur?
    instructeur.present?
  end

  def gestionnaire?
    gestionnaire.present?
  end

  def expert?
    expert.present?
  end

  # Reading other people's dossiers trades staying signed in for a bounded
  # session. `expert?` is in: the rule follows the data, not the way the role was
  # granted. The keys are the models including GrantsSessionLifetimeConcern.
  #
  # The instructeur matches TRUSTED_DEVICE_PERIOD so session and device trust
  # expire together. The expert follows, with no trusted device of their own.
  SESSION_MAX_LIFETIMES = {
    administrateur: 1.week,
    gestionnaire: 1.week,
    instructeur: TrustedDeviceConcern::TRUSTED_DEVICE_PERIOD,
    expert: TrustedDeviceConcern::TRUSTED_DEVICE_PERIOD,
  }.freeze

  # A purge horizon and not a policy: what an usager actually meets is
  # INACTIVITY_WINDOW.
  USAGER_SESSION_MAX_LIFETIME = 1.year

  # Several roles take the shortest. The `gestionnaire?` call is the one role
  # User does not eager load, so it costs a query -- paid once, when a session
  # opens, not on every request.
  def session_max_lifetime
    SESSION_MAX_LIFETIMES
      .filter_map { |role, lifetime| lifetime if public_send(:"#{role}?") }
      .min || USAGER_SESSION_MAX_LIFETIME
  end

  # Not `:logout_device`: the trusted device counter is one per account, so
  # bumping it to sign one device out would hit every other.
  TOTAL_REVOCATION_REASONS = [:logout_all, :support, :password_change].freeze

  def crisp_segments
    segments = []
    segments << 'administrateur' if administrateur?
    segments << 'instructeur' if instructeur?
    segments << 'expert' if expert?
    segments << 'usager' if segments.empty?
    segments
  end

  def can_france_connect?
    !administrateur? && !instructeur?
  end

  def france_connected_with_one_identity?
    france_connect_informations.size == 1
  end

  # Once an identity is unlinked, no provider vouches any longer for the sessions it opened.
  # The rows opened before methods were recorded go too: LegacyLoginMethodConcern would
  # file them as password ones, the identity gone.
  def revoke_france_connect_sessions!
    user_sessions.where(login_method: [:france_connect, :france_connect_plus, nil]).revoke_all!(:france_connect_unlinked)
  end

  def can_prefill_from_fc?(with_gender:)
    france_connected_with_one_identity? && france_connect_informations.first.complete?(with_gender:)
  end

  def can_be_deleted?
    deletion_blockers.empty?
  end

  # The roles and records that keep the account alive, keyed by cause, for the manager.
  def deletion_blockers
    blockers = { administrateur:, instructeur: }.compact
    blockers.merge!(expert.deletion_blockers) if expert
    blockers
  end

  def delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)
    transaction do
      if !can_be_deleted?
        raise "Cannot delete this user: administrateur, instructeur, or expert still named by an avis or a message"
      end

      # delete invites
      Invite.where(dossier: dossiers).destroy_all

      expert&.destroy_unanswered_avis!
      delete_and_keep_track_dossiers(super_admin, reason:)
      destroy!
    end
  end

  def delete_and_keep_track_dossiers(super_admin, reason:)
    transaction do
      # delete dossiers brouillon
      dossiers.state_brouillon.each do |dossier|
        dossier.hide_and_keep_track!(dossier.user, reason)
      end
      dossiers.state_brouillon.find_each { purge_or_raise(it) }

      # delete dossiers en_construction
      dossiers.state_en_construction.where(hidden_by_user_at: nil).find_each do |dossier|
        dossier.hide_and_keep_track!(dossier.user, reason)
      end
      dossiers.state_en_construction.find_each { purge_or_raise(it) }

      # delete dossiers terminé
      dossiers.state_termine.where(hidden_by_user_at: nil).find_each do |dossier|
        dossier.hide_and_keep_track!(dossier.user, reason)
      end
      dossiers.update_all(deleted_user_email_never_send: email, user_id: nil, dossier_transfer_id: nil)
    end
  end

  def merge(old_user)
    transaction do
      absorb(old_user)
      old_user.destroy
    end
  end

  # Like merge, but the old account stays.
  def absorb(old_user)
    raise "Merging same user, no way" if old_user.id == self.id
    transaction do
      old_user.dossiers.update_all(user_id: id)
      old_user.invites.update_all(user_id: id)
      old_user.merge_logs.update_all(user_id: id)
      old_user.targeted_user_links.update_all(user_id: id)
      old_user.contact_forms.update_all(user_id: id)
      old_user.deleted_dossiers.update_all(user_id: id)

      # Move or merge old user's roles to the user
      [
        [old_user.instructeur, instructeur],
        [old_user.expert, expert],
        [old_user.administrateur, administrateur],
      ].each do |old_role, targeted_role|
        if targeted_role.nil?
          old_role&.update!(user: self)
        else
          targeted_role.merge(old_role)
        end
      end
      # (Ensure the old user doesn't reference its former roles anymore)
      old_user.reload

      merge_logs.create(from_user_id: old_user.id, from_user_email: old_user.email)
    end
  end

  def ask_for_merge(requested_user)
    update!(requested_merge_into: requested_user, unconfirmed_email: nil)
    UserMailer.ask_for_merge(self, requested_user.email).deliver_later
    send_devise_notification(:email_changed, to: email)
  end

  def send_devise_notification(notification, *args)
    devise_mailer.send(notification, self, *args).deliver_later
  end

  def active_for_authentication?
    super && blocked_at.nil?
  end

  def unverified_email? = !email_verified_at?

  def last_pro_connect_information
    pro_connect_informations.order(updated_at: :desc).first
  end

  private

  # The trusted device cookie is self-asserting: bumping the version is the only
  # thing that reaches it. Pending email tokens open a session, so they go too.
  def revoke_account_wide!(reason)
    return if !TOTAL_REVOCATION_REASONS.include?(reason.to_sym)

    increment!(:trusted_device_version)
    instructeur&.trusted_device_tokens&.delete_all
  end

  def purge_or_raise(dossier)
    dossier.purge_discarded
    raise "Cannot delete this user: dossier #{dossier.id} could not be purged" if !dossier.destroyed?
  end

  def does_not_merge_on_self
    return if requested_merge_into_id != self.id
    errors.add(:requested_merge_into, :same)
  end

  def link_invites!
    Invite.where(email: email).update_all(user_id: id)
  end

  # we just want to remove the devise format validator
  #   https://github.com/heartcombo/devise/blob/main/lib/devise/models/validatable.rb#L30
  def remove_devise_email_format_validator
    _validators[:email]&.reject! { _1.is_a?(ActiveModel::Validations::FormatValidator) }
    _validate_callbacks.each do |callback|
      next if !callback.filter.is_a?(ActiveModel::Validations::FormatValidator)
      next if !callback.filter.attributes.include? :email

      callback.filter.attributes.delete(:email)
    end
  end
end
