# frozen_string_literal: true

class ChampSuggestions::TextSuggestion < ChampSuggestion
  SINGLE_LINE_TYPES = ['text', 'formatted'].freeze

  # A line break would be lost or rejected by a single-line target.
  def self.convert(value, target_type_champ:, **)
    value if !SINGLE_LINE_TYPES.include?(target_type_champ.to_s) || !value.match?(/[\r\n]/)
  end
end
