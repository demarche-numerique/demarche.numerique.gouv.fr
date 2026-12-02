# frozen_string_literal: true

# The forms ask for each contact mean with a checkbox. Without a checkbox (CSV import),
# a mean counts as chosen when its field is filled in.
module ContactMeansConcern
  extend ActiveSupport::Concern

  included do
    attribute :contact_by_link, :boolean
    attribute :contact_by_email, :boolean

    before_validation :clear_unchosen_contact_means
  end

  def contact_by_link = super.nil? ? contact_link.present? : super
  def contact_by_email = super.nil? ? email.present? : super

  private

  # an unchecked mean hides its field in the form, so its value must not be kept
  def clear_unchosen_contact_means
    self.contact_link = nil if read_attribute(:contact_by_link) == false
    self.email = nil if read_attribute(:contact_by_email) == false
  end
end
