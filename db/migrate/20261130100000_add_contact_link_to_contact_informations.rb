# frozen_string_literal: true

class AddContactLinkToContactInformations < ActiveRecord::Migration[8.1]
  def change
    add_column :contact_informations, :contact_link, :string
    change_column_null :contact_informations, :email, true
  end
end
