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

  # The matching compares days: a datetime keeps two times of the same day apart.
  def self.comparison_key(type_champ, value)
    return super if type_champ.to_s != 'datetime'

    Time.zone.iso8601(value).to_i if value.present?
  rescue ArgumentError
    nil
  end

  def label
    if type_champ == 'datetime'
      I18n.l(Time.zone.iso8601(value), format: :short_with_time)
    else
      I18n.l(Date.iso8601(value), format: :short)
    end
  end
end
