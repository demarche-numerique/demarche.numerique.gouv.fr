# frozen_string_literal: true

class ProConnectMigration < ApplicationRecord
  PENDING_FOR = 30.minutes
  SUPPORT_STATES = ['domain_mismatch', 'existing_account'].freeze
  CODE_VALIDITY = 10.minutes
  MAX_CODE_ATTEMPTS = 5
  RESEND_AFTER = 1.minute
  # Measured on the .gouv.fr addresses of the service-public directory. A nominative address
  # caught here is shown to its owner as the one not to use: rare, and the support's to sort out.
  FUNCTIONAL_MAILBOX_PREFIXES = [
    'service', 'contact', 'accueil', 'secretariat', 'secretaire', 'communication', 'courrier', 'direct', 'prefecture',
    'souspref', 'sousdir', 'admin', 'info', 'webmaster', 'webmestre', 'noreply', 'postmaster', 'association', 'archive',
    'mission', 'consulat', 'ambafrance', 'chancellerie', 'commissariat', 'police', 'academie', 'rectorat', 'conciliateur',
    'codefi', 'droitsdesfemmes', 'guichet', 'cabinet', 'support', 'assistance', 'gestion', 'plateforme', 'cellule',
  ].freeze
  # Acronyms of services and words close to a surname: only as a whole word, so that cedric.martin keeps the hint.
  FUNCTIONAL_MAILBOX_WORD = /\A(?:ce|sgc|sgar|sgae|sg|sp|pref|ddt|ddtm|ddets|ddetspp|ddcs|ddcspp|ddpp|ddfip|drfip|dfip|ddsp|dreal|dreets|deets|draaf|daaf|drac|deal|ars|dsden|udap|sdap|spfe|spf|sdif|sie|sip|sde|cad|dgs|dgas|dga|dgt|dgos|dg|drh|rh|dsi|dsn|dnum|dircofi|dir|dmd|ud|ggd|dares|drari|prs|sec|com|bureau|pole|bal|demarches?|demat|dematerialisation|teleservices?|t\d+)(?![a-z])/

  belongs_to :user
  belongs_to :target_user, class_name: 'User', optional: true
  belongs_to :parent, class_name: 'ProConnectMigration', optional: true
  has_many :children, class_name: 'ProConnectMigration', foreign_key: :parent_id, inverse_of: :parent, dependent: nil

  enum :state, {
    started: 'started',
    same_email: 'same_email',
    domain_mismatch: 'domain_mismatch',
    existing_account: 'existing_account',
    awaiting_code: 'awaiting_code',
    renamed: 'renamed',
    granted: 'granted',
  }

  scope :pending, -> { started.where(created_at: PENDING_FOR.ago..) }
  scope :sent_to_support, -> { where(state: SUPPORT_STATES, updated_at: PENDING_FOR.ago..) }
  scope :waiting_for_code, -> { awaiting_code.where(updated_at: PENDING_FOR.ago..) }
  scope :completed, -> { where(state: [:renamed, :granted]) }
  scope :transferred, -> { granted.where(parent_id: nil) }
  scope :joinable, -> { transferred.where(shared: true) }
  scope :shown_on_account, -> (user) do
    completed.where(target_user: user)
      .or(transferred.where(user:))
      .or(renamed.where(source_email: user.email))
  end

  def self.joinable_for(account)
    joinable.find_by(user: account) if Flipper.enabled?(:administrateur_pro_connect_migration, account)
  end

  # ProConnect skips its email page when given a hint, and sends the agent straight to the
  # provider of the domain under that address: a shared mailbox is not theirs to use,
  # and the address of a co-holder is shared by definition.
  def login_hint
    source_email if parent_id.nil? && !functional_mailbox?
  end

  def identify!(auth:)
    update!(pro_connect_email: auth.email, state: outcome_for(auth.email))
  end

  def sent_to_support? = state.in?(SUPPORT_STATES)

  def send_code!(browser)
    code = SecureRandom.random_number(1_000_000).to_s.rjust(6, '0')
    # Leaves updated_at at the ProConnect return, which bounds waiting_for_code.
    update_columns(code_digest: digest(code), code_sent_at: Time.current)
    UserMailer.pro_connect_migration_code(self, code, browser_description(browser)).deliver_later
  end

  # Counted in one statement: two requests in flight cannot both pass the last attempt.
  def verify_code(code)
    counted = self.class.awaiting_code
      .where(id:, code_sent_at: CODE_VALIDITY.ago.., code_attempts: ...MAX_CODE_ATTEMPTS)
      .update_counters(code_attempts: 1) == 1

    counted && ActiveSupport::SecurityUtils.secure_compare(code_digest, digest(code.to_s.gsub(/\s/, '')))
  end

  def resend_code!(browser)
    claimed = self.class.awaiting_code.where(id:, code_sent_at: ..RESEND_AFTER.ago).update_all(code_sent_at: Time.current) == 1
    send_code!(browser) if claimed
    claimed
  end

  def code_expired? = code_sent_at <= CODE_VALIDITY.ago

  def attempts_spent? = code_attempts >= MAX_CODE_ATTEMPTS

  def complete!(auth:, shared:)
    shared || pro_connect_email_taken? ? transfer!(auth:, shared:) : rename!(auth:)
  end

  def pro_connect_email_taken? = User.exists?(email: pro_connect_email)

  def mailbox_shared? = (parent || self).shared?

  def rename!(auth:)
    transaction do
      # Without the default eager_load: PostgreSQL refuses FOR UPDATE on an outer join.
      account = User.unscope(:eager_load).lock.find(user_id)
      next false if taken_over?(account) || auth.email != pro_connect_email

      update!(
        state: :renamed, target_user: account, shared: false,
        procedure_ids: owned_procedure_ids(account), groupe_instructeur_ids: assigned_groupe_instructeur_ids(account)
      )
      account.skip_reconfirmation!
      account.update!(email: pro_connect_email, email_verified_at: Time.current, unconfirmed_email: nil, requested_merge_into: nil)
      account.administrateur.update!(pro_connect_required_at: Time.current)
      ProConnectInformation.record!(user: account, auth:)
      true
    end
  end

  # The shared account stays, empty and closed: its co-holders sign in with it to migrate in turn.
  def transfer!(auth:, shared:)
    transaction do
      mailbox = User.unscope(:eager_load).lock.find(user_id)
      next false if taken_over?(mailbox) || auth.email != pro_connect_email || outcome_for(pro_connect_email) != :awaiting_code

      target = User.find_or_create_for_pro_connect!(pro_connect_email)
      next false if refusal_for(target)

      procedure_ids = owned_procedure_ids(mailbox)
      groupe_instructeur_ids = assigned_groupe_instructeur_ids(mailbox)
      followed_dossier_ids = Follow.active.where(instructeur: mailbox.instructeur).joins(:dossier).merge(Dossier.en_cours).pluck(:dossier_id)
      api_token_ids = mailbox.administrateur.api_tokens.authenticable.unexpired.ids

      pin_api_tokens_before_granting(target.administrateur, procedure_ids) if target.administrateur
      target.absorb(mailbox)
      pin_full_access_api_tokens(APIToken.where(id: api_token_ids), procedure_ids)
      copy_flipper_actors(from: mailbox, to: target)

      target.reload
      empty_instructeur!(mailbox.instructeur, into: target.instructeur) if mailbox.instructeur
      target.tighten_sessions!(target.session_max_lifetime)
      target.administrateur.update!(pro_connect_required_at: Time.current) if !target.administrateur.pro_connect_required_at?
      close_mailbox!(mailbox)

      ProConnectInformation.record!(user: target, auth:)
      update!(state: :granted, target_user: target, shared:, procedure_ids:, groupe_instructeur_ids:, followed_dossier_ids:, api_token_ids:)
      true
    end
  end

  def grant!(auth:)
    transaction do
      lock!
      next false if auth.email != pro_connect_email || outcome_for(pro_connect_email) != :awaiting_code

      target = User.find_or_create_for_pro_connect!(pro_connect_email)
      next false if refusal_for(target)

      copy_rights_to(target, procedure_ids: parent.procedure_ids, groupe_instructeur_ids: parent.groupe_instructeur_ids)
      copy_follows_to(target.instructeur)
      copy_flipper_actors(from: parent.user, to: target)
      ProConnectInformation.record!(user: target, auth:)
      update!(state: :granted, target_user: target)
      true
    end
  end

  def address_taken_by
    User.find_by(email: source_email) if renamed?
  end

  def granted_to?(user) = children.granted.exists?(target_user: user)

  def migrated_by?(user) = user == target_user || granted_to?(user)

  def refusal_for(target)
    if parent&.migrated_by?(target)
      :already_migrated
    elsif target.emptied_by_migration?
      target == user ? :shared_address : :emptied_address
    end
  end

  def account_has_api_tokens? = account_api_tokens.exists?

  # The first migrant may have handed them over since.
  def first_migrant_has_api_tokens?
    account_api_tokens.exists?(administrateurs: { user_id: (parent || self).target_user_id })
  end

  private

  def taken_over?(account)
    account.email != source_email || self.class.completed.exists?(user: account, parent_id: nil)
  end

  # Instructeur#merge leaves the rows that double those of the first migrant, on the groupes both reviewed.
  def empty_instructeur!(instructeur, into:)
    settings = into.instructeurs_procedures.index_by(&:procedure_id)
    instructeur.instructeurs_procedures.each do |left|
      settings[left.procedure_id].update!(left.attributes.filter { |name, value| name.include?('_email_') && value })
    end

    assign_tos = into.assign_to.includes(:procedure_presentation).index_by(&:groupe_instructeur_id)
    instructeur.assign_to.includes(:procedure_presentation).find_each do |left|
      view = left.procedure_presentation
      assign_to = assign_tos[left.groupe_instructeur_id]

      if view && assign_to.procedure_presentation.nil? && Procedure.with_discarded.exists?(admin_default_procedure_presentation_id: view.id)
        view.update_column(:assign_to_id, assign_to.id)
      else
        view&.destroy!
      end
    end

    [instructeur.assign_to, instructeur.follows, instructeur.dossier_notifications, instructeur.instructeurs_procedures].each(&:delete_all)
  end

  # Its administrateur profile carries the closing and lets the co-holders in; without an instructeur
  # one, a sign out would leave the ProConnect session of the mailbox open.
  def close_mailbox!(mailbox)
    mailbox.create_administrateur! if mailbox.administrateur.nil?
    mailbox.create_instructeur! if mailbox.instructeur.nil?
    mailbox.administrateur.update!(pro_connect_required_at: Time.current)
    mailbox.update!(unconfirmed_email: nil, requested_merge_into: nil, requested_merge_from: [])
    APIToken.where(transfer_recipient: mailbox.administrateur).update_all(transfer_recipient_id: nil)
  end

  # Straight to the gates: Flipper.enable_actor raises once a feature has 500 actors.
  def copy_flipper_actors(from:, to:)
    gates = Flipper::Adapters::ActiveRecord::Gate
    features = gates.where(key: 'actors', value: from.flipper_id).pluck(:feature_key)
    gates.insert_all(features.map { { feature_key: it, key: 'actors', value: to.flipper_id } })
  end

  def copy_rights_to(user, procedure_ids:, groupe_instructeur_ids:)
    user.create_instructeur! if user.instructeur.nil?
    user.become_administrateur! if user.administrateur.nil?
    administrateur = user.administrateur
    administrateur.update!(pro_connect_required_at: Time.current) if !administrateur.pro_connect_required_at?

    procedures = Procedure.with_discarded.where(id: procedure_ids)
    pin_api_tokens_before_granting(administrateur, procedures.ids)

    procedures.find_each do |procedure|
      AdministrateursProcedure.create_or_find_by!(administrateur:, procedure:)
    end
    # Before the groupes, which notify of their dossiers according to these settings.
    copy_settings_to(user.instructeur)
    GroupeInstructeur.where(id: groupe_instructeur_ids).find_each { it.add(user.instructeur) }
  end

  def copy_settings_to(instructeur)
    procedure_ids = GroupeInstructeur.where(id: parent.groupe_instructeur_ids).select(:procedure_id)
    settings = InstructeursProcedure.where(instructeur: first_migrant_instructeur, procedure_id: procedure_ids)
    first_position = instructeur.instructeurs_procedures.maximum(:position).to_i + 1

    InstructeursProcedure.insert_all(settings.map { copied_row(it, to: instructeur).merge('position' => first_position + it.position) })
  end

  # Read on the first migrant, who may have read or unfollowed some of them since.
  def copy_follows_to(instructeur)
    # One by dossier: two requests at once can leave two active follows of the same one.
    follow_ids = Follow.active
      .where(instructeur: first_migrant_instructeur, dossier_id: parent.followed_dossier_ids)
      .where.not(dossier_id: instructeur.follows.select(:dossier_id))
      .joins(:dossier).where(dossiers: { groupe_instructeur_id: instructeur.assign_to.select(:groupe_instructeur_id) })
      .group(:dossier_id).maximum(:id)

    copy_rows(Follow.where(id: follow_ids.values), to: instructeur)
    copy_notifications_to(instructeur, dossier_ids: follow_ids.keys)
  end

  def copy_notifications_to(instructeur, dossier_ids:)
    copy_rows(DossierNotification.where(instructeur: first_migrant_instructeur, dossier_id: dossier_ids), to: instructeur)

    InstructeursProcedure::NOTIFICATION_COLUMNS.each do |notification_type, column|
      procedures = instructeur.instructeurs_procedures.where(column => 'none').select(:procedure_id)
      dossiers = Dossier.where(id: dossier_ids, groupe_instructeur: GroupeInstructeur.where(procedure_id: procedures))
      instructeur.dossier_notifications.where(notification_type:, dossier: dossiers).delete_all
    end
  end

  def first_migrant_instructeur = parent.target_user&.instructeur

  # In bulk, since a Follow touches its dossier.
  def copy_rows(rows, to:)
    rows.in_batches(of: 1_000) do |batch|
      batch.klass.insert_all(batch.map { copied_row(it, to:) })
    end
  end

  def copied_row(row, to:) = row.attributes.except('id', 'created_at', 'updated_at').merge('instructeur_id' => to.id)

  # A full access token would open the procedures its administrateur is about to receive.
  def pin_api_tokens_before_granting(administrateur, procedure_ids)
    own_procedure_ids = administrateur.procedures.with_discarded.ids
    pin_full_access_api_tokens(administrateur.api_tokens, own_procedure_ids) if (procedure_ids - own_procedure_ids).any?
  end

  def pin_full_access_api_tokens(api_tokens, procedure_ids)
    api_tokens.authenticable.unexpired.where(allowed_procedure_ids: nil).lock.each do |token|
      token.pin_procedures(procedure_ids)
      token.save!
    end
  end

  def functional_mailbox?
    local_part = source_email.split('@').first
    local_part.delete('._-').start_with?(*FUNCTIONAL_MAILBOX_PREFIXES) || local_part.match?(FUNCTIONAL_MAILBOX_WORD)
  end

  def outcome_for(email)
    if domain(email) != domain(source_email)
      :domain_mismatch
    elsif User.find_by(email:)&.active_for_authentication? == false
      # Unconfirmed, blocked or locked: it would receive the rights, then the sign in would fail.
      :existing_account
    elsif parent.nil? && email == source_email
      :same_email
    else
      :awaiting_code
    end
  end

  def domain(email) = email.split('@').last

  def digest(code)
    key = Rails.application.key_generator.generate_key('pro_connect_migration_code')
    OpenSSL::HMAC.hexdigest('SHA256', key, "#{id}:#{code}")
  end

  def browser_description(browser)
    "#{browser.name} #{browser.full_version} (#{browser.platform.name})" if browser.known?
  end

  # A transfer leaves none on the shared account: the ones it had then are recorded.
  def account_api_tokens
    origin = parent || self
    api_tokens = APIToken.authenticable.unexpired.joins(:administrateur)

    origin.granted? ? api_tokens.where(id: origin.api_token_ids) : api_tokens.where(administrateurs: { user_id: })
  end

  # The manager rows are the support accesses of super admins.
  def owned_procedure_ids(account)
    account.administrateur.administrateurs_procedures.where(manager: [false, nil]).pluck(:procedure_id)
  end

  def assigned_groupe_instructeur_ids(account)
    AssignTo.where(instructeur: account.instructeur, manager: [false, nil]).pluck(:groupe_instructeur_id)
  end
end
