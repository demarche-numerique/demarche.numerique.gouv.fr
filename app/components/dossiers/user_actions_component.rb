# frozen_string_literal: true

class Dossiers::UserActionsComponent < ApplicationComponent
  GROUPS = [[:progress_page, :application_page, :messaging_page], [:continue_draft, :edit, :duplicate, :transfer], [:destroy]].freeze

  def initialize(dossier:, user:)
    @dossier = dossier
    @user = user
  end

  def groups
    GROUPS
      .map { |group| group.filter { public_send(:"#{it}?") } }
      .reject(&:empty?)
  end

  def progress_page? = submitted?

  def application_page? = submitted?

  def messaging_page? = submitted?

  def continue_draft? = dossier.editable_draft?

  def edit? = dossier.en_construction? && !dossier.read_only?

  def duplicate? = owner? && accepts_new_dossiers?

  def transfer? = owner?

  def destroy? = dossier.can_be_deleted_by_user?

  private

  attr_reader :dossier, :user

  def submitted? = !dossier.brouillon?

  def owner? = user.owns?(dossier)

  def accepts_new_dossiers? = dossier.procedure.accepts_new_dossiers? || dossier.procedure.replaced_by_procedure?

  def destroy_confirmation
    if dossier.transfer.present?
      t('views.users.dossiers.dossier_action.delete_dossier_with_transfer_confirm', email: dossier.transfer.email)
    else
      t('views.users.dossiers.dossier_action.delete_dossier_confirm')
    end
  end
end
