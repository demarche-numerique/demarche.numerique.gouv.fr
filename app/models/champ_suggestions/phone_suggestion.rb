# frozen_string_literal: true

class ChampSuggestions::PhoneSuggestion < ChampSuggestion
  # We fill in what the champ displays.
  def self.convert(value, **) = TypesDeChamp::PhoneTypeDeChamp.displayed_value(value)
end
