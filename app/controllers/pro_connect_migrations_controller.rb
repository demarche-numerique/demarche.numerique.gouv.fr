# frozen_string_literal: true

class ProConnectMigrationsController < ApplicationController
  include ProConnectMigrationConcern

  before_action :authenticate_administrateur!, only: :completed
  before_action :set_migration_waiting_for_code, only: [:code, :verify_code, :resend_code, :sharing, :update_sharing]
  before_action :redirect_to_sharing_once_code_verified, only: [:code, :verify_code, :resend_code]
  before_action :redirect_to_code_until_verified, only: [:sharing, :update_sharing]

  def show
    @migration = pro_connect_migration_in_session(ProConnectMigration.pending)
    redirect_to new_user_session_path if @migration.nil?
  end

  def support
    @migration = pro_connect_migration_in_session(ProConnectMigration.sent_to_support)
    redirect_to new_user_session_path if @migration.nil?
  end

  def code
  end

  def verify_code
    return retry_or_start_over if !@migration.verify_code(params[:code])
    return complete_migration { @migration.grant!(auth: it) } if @migration.parent

    session[CODE_VERIFIED_SESSION_KEY] = @migration.id
    redirect_to pro_connect_migration_sharing_path
  end

  def sharing
    @existing_account = @migration.pro_connect_email_taken?
  end

  def update_sharing
    shared = params.expect(:shared) == 'true'
    complete_migration { @migration.complete!(auth: it, shared:) }
  end

  def resend_code
    if @migration.resend_code!(browser)
      redirect_to pro_connect_migration_code_path, notice: t('.sent', source_email: @migration.source_email)
    else
      redirect_to pro_connect_migration_code_path, alert: t('.too_soon')
    end
  end

  def completed
    return redirect_to admin_procedures_path if !current_administrateur.pro_connect_required_at?

    @migration = ProConnectMigration.completed.where(target_user: current_user).last
  end

  private

  def set_migration_waiting_for_code
    @migration = pro_connect_migration_in_session(ProConnectMigration.waiting_for_code)
    return if @migration.present?

    flash.alert = t('pro_connect_migrations.code.timed_out') if session[SESSION_KEY].present?
    forget_pro_connect_migration
    redirect_to new_user_session_path
  end

  def code_verified? = session[CODE_VERIFIED_SESSION_KEY] == @migration.id

  def redirect_to_sharing_once_code_verified
    redirect_to pro_connect_migration_sharing_path if code_verified?
  end

  def redirect_to_code_until_verified
    redirect_to pro_connect_migration_code_path if !code_verified?
  end

  def complete_migration
    auth = kept_pro_connect_authentication
    forget_pro_connect_migration
    return redirect_to new_user_session_path, alert: refusal_message if !yield(auth)

    UserMailer.pro_connect_migration_completed(@migration).deliver_later if @migration.mailbox_shared?

    sign_in_with_pro_connect(@migration.target_user, id_token: auth.id_token, mfa: true)
    remember_administrateur_device
    redirect_to pro_connect_migration_completed_path
  end

  def refusal_message
    target = User.find_by(email: @migration.pro_connect_email)
    reason = @migration.refusal_for(target) if target

    case reason
    when :already_migrated then t('pro_connect_migrations.already_migrated', email: @migration.pro_connect_email)
    when :shared_address then t('pro_connect_migrations.shared_address', email: @migration.pro_connect_email)
    when :emptied_address then t('pro_connect_migrations.emptied_address', email: @migration.pro_connect_email, source_email: @migration.source_email)
    else t('pro_connect_migrations.conflict')
    end
  end

  def retry_or_start_over
    if @migration.reload.attempts_spent?
      forget_pro_connect_migration
      redirect_to new_user_session_path, alert: t('pro_connect_migrations.verify_code.attempts_spent')
    else
      @error = @migration.code_expired? ? t('pro_connect_migrations.verify_code.expired_code') : t('pro_connect_migrations.verify_code.wrong_code')
      render :code, status: :unprocessable_content
    end
  end
end
