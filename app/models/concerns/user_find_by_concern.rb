# frozen_string_literal: true

module UserFindByConcern
  extend ActiveSupport::Concern

  class_methods do
    def by_email(email)
      find_by(users: { email: email })
    end

    def find_all_by_identifier(ids: [], emails: [])
      find_all_by_identifier_with_emails(ids:, emails:).first
    end

    def find_all_by_identifier_with_emails(ids: [], emails: [])
      valid_emails, invalid_emails = emails.partition { StrictEmailValidator::REGEXP.match?(_1) }

      [
        where(id: ids).or(where(users: { email: valid_emails })).distinct(:id),
        valid_emails,
        invalid_emails,
      ]
    end

    def find_all_invitable_with_emails(ids: [], emails: [])
      profiles, valid_emails, invalid_emails = find_all_by_identifier_with_emails(ids:, emails:)
      emptied = User.emptied_by_migration
      emptied_emails = emptied.where(email: valid_emails).or(emptied.where(id: unscope(:eager_load).where(id: ids).select(:user_id))).pluck(:email)

      [
        profiles.where.not(user_id: ProConnectMigration.transferred.select(:user_id)),
        valid_emails - emptied_emails,
        invalid_emails + emptied_emails,
      ]
    end
  end
end
