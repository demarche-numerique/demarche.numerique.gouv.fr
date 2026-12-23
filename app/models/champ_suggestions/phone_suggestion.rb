# frozen_string_literal: true

class ChampSuggestions::PhoneSuggestion < ChampSuggestion
  # We fill in what we display.
  def self.convert(value, **) = formatted(value)

  def self.formatted(value)
    phone = Phonelib.parse(value, 'FR')
    return value if phone.invalid?

    phone.country == 'FR' ? phone.national : phone.international
  end
end
