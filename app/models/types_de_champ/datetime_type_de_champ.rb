# frozen_string_literal: true

class TypesDeChamp::DatetimeTypeDeChamp < TypesDeChamp::TemporalTypeDeChamp
  def self.column_type = :datetime
  def birthdate? = false

  def typed_champ_value(champ) = localized_time(champ, :default)

  def typed_champ_value_for_api(champ, version: 2)
    version == 2 ? localized_time(champ, :api_datetime) : super
  end

  private

  def localized_time(champ, format)
    I18n.l(Time.zone.parse(champ.value), format:)
  end
end
