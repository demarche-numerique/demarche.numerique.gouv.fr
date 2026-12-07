# frozen_string_literal: true

class TypesDeChamp::DateTypeDeChamp < TypesDeChamp::TemporalTypeDeChamp
  def self.option_keys = super.push(:birthdate, :prefill_with_france_connect_information)
  def self.column_type = :date

  store_accessor :options, :birthdate, :prefill_with_france_connect_information
  boolean_options :birthdate, :prefill_with_france_connect_information

  before_save :clear_conflicting_options, if: :birthdate?
  before_save :clear_prefill_with_france_connect_information, if: -> { !birthdate? }

  def typed_champ_value(champ) = localized_date(champ, :long)

  # The API keeps its own frozen format: integrators parse it.
  def typed_champ_value_for_api(champ, version: 2)
    version == 2 ? localized_date(champ, :api) : super
  end

  private

  def localized_date(champ, format)
    I18n.l(Time.zone.parse(champ.value).to_date, format:)
  rescue ArgumentError
    champ.value.presence || "" # old dossiers can have not parseable dates
  end

  def clear_conflicting_options
    self.date_in_past = nil
    self.range_date = nil
    self.start_date = nil
    self.end_date = nil
  end

  def clear_prefill_with_france_connect_information
    self.prefill_with_france_connect_information = nil
  end
end
