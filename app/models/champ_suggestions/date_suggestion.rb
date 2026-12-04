# frozen_string_literal: true

class ChampSuggestions::DateSuggestion < ChampSuggestion
  def self.convert(value, source_type_champ:, target_type_champ:, **)
    case target_type_champ.to_s
    when 'date'
      Date.iso8601(value.first(10)).iso8601
    when 'datetime'
      # A date carries no hour: the target would get an invented one.
      Time.zone.iso8601(value).iso8601 if source_type_champ.to_s == 'datetime'
    end
  rescue ArgumentError
    nil
  end

  def label
    value = attributes_for['value']

    if type_champ == 'datetime'
      time = Time.zone.iso8601(value)
      "#{I18n.l(time.to_date, format: :short)} #{I18n.l(time, format: '%H:%M')}"
    else
      I18n.l(Date.iso8601(value), format: :short)
    end
  end
end
