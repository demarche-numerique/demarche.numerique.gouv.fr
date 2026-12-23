# frozen_string_literal: true

class EmptiedAccountNoticeComponent < ApplicationComponent
  def initialize(user:)
    @migration = ProConnectMigration.transferred.find_by(user:)
  end

  def render? = @migration.present?

  private

  def email = @migration.target_user&.email || @migration.pro_connect_email

  def joinable? = ProConnectMigration.joinable_for(@migration.user).present?
end
