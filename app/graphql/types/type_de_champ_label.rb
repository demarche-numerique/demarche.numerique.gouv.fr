# frozen_string_literal: true

module Types
  # The French label of a type de champ, read from the locale files so that the schema
  # documentation follows a rename. Descriptions are built when a class loads, possibly
  # during a request in another locale: the locale is pinned, and a missing key raises.
  module TypeDeChampLabel
    def self.[](type_champ)
      I18n.t!(type_champ, scope: [:activerecord, :attributes, :type_de_champ, :type_champs], app_name: APPLICATION_NAME, locale: :fr)
    end
  end
end
