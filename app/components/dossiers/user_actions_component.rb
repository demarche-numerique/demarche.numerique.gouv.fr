# frozen_string_literal: true

class Dossiers::UserActionsComponent < ApplicationComponent
  def initialize(dossier:, user:)
    @dossier = dossier
    @user = user
  end

  GROUPS = [[:edit], [:duplicate, :transfer], [:destroy]].freeze

  def render? = groups.any?

  def groups
    GROUPS
      .map { |group| group.filter { public_send(:"#{it}?") } }
      .reject(&:empty?)
  end

  def edit? = dossier.en_construction? && !dossier.read_only?

  def duplicate? = owner? && accepts_new_dossiers?

  def transfer? = owner?

  def destroy? = dossier.can_be_deleted_by_user?

  private

  attr_reader :dossier, :user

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
