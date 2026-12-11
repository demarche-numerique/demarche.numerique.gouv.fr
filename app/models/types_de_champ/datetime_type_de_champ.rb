# frozen_string_literal: true

class TypesDeChamp::DatetimeTypeDeChamp < TypesDeChamp::TemporalTypeDeChamp
  def self.column_type = :datetime
  def birthdate? = false

  def typed_champ_value(champ)
    I18n.l(Time.zone.parse(champ.value))
  end

  def typed_champ_value_for_api(champ, version: 2)
    version == 2 ? I18n.l(Time.zone.parse(champ.value), format: :api_datetime) : super
  end
end
