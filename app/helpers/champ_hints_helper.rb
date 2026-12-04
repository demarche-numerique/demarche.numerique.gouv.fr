# frozen_string_literal: true

module ChampHintsHelper
  # What a type de champ asks of its value, in words. Takes the type de champ,
  # or a champ: it answers for its type.
  def constraint_hints(source)
    if source.formatted?
      formatted_champ_hints(source)
    elsif source.date? || source.datetime?
      date_hints(source)
    elsif source.integer_number? || source.decimal_number?
      number_hints(source)
    elsif source.textarea?
      text_hints(source)
    else
      []
    end
  end

  private

  def formatted_champ_hints(source)
    if source.formatted_simple?
      hints = []

      letters_accepted = source.letters_accepted?
      numbers_accepted = source.numbers_accepted?
      special_characters_accepted = source.special_characters_accepted?

      allowed_parts = []
      allowed_parts << :letters if letters_accepted
      allowed_parts << :numbers if numbers_accepted
      allowed_parts << :special_characters if special_characters_accepted

      if allowed_parts.any?
        allowed_key = allowed_parts.join('_and_')
        hints << I18n.t("activerecord.attributes.champs/formatted_champ.hints.allowed.#{allowed_key}")
      end

      min = source.min_character_length
      max = source.max_character_length

      if min.present? && max.present?
        if min == max
          hints << I18n.t('activerecord.attributes.champs/formatted_champ.hints.range.exactly', count: min)
        else
          hints << I18n.t('activerecord.attributes.champs/formatted_champ.hints.range.both', min:, max:)
        end
      elsif min.present?
        hints << I18n.t('activerecord.attributes.champs/formatted_champ.hints.range.min_only', min:)
      elsif max.present?
        hints << I18n.t('activerecord.attributes.champs/formatted_champ.hints.range.max_only', max:)
      end

      hints
    elsif source.formatted_advanced?
      []
    else
      []
    end
  end

  def date_hints(source)
    hints = []

    if source.date_in_past?
      hints << I18n.t('activerecord.attributes.champs/date_champ.hints.date_in_past')
    end

    if source.range_date?
      start_date = date_bound(source.start_date)
      end_date   = date_bound(source.end_date)

      if start_date && end_date
        hints << I18n.t('activerecord.attributes.champs/date_champ.hints.range.both',
                        start_date: I18n.l(start_date, format: :short),
                        end_date: I18n.l(end_date, format: :short))
      elsif start_date
        hints << I18n.t('activerecord.attributes.champs/date_champ.hints.range.start_date_only',
                        start_date: I18n.l(start_date, format: :short))
      elsif end_date
        hints << I18n.t('activerecord.attributes.champs/date_champ.hints.range.end_date_only',
                        end_date: I18n.l(end_date, format: :short))
      end
    end

    hints
  end

  # a bound that cannot be read is no bound, as for the validators
  def date_bound(value)
    Time.zone.parse(value.to_s)&.to_date
  rescue ArgumentError
    nil
  end

  def number_hints(source)
    hints = []

    if source.positive_number?
      hints << I18n.t('activerecord.attributes.champs/decimal_number_champ.hints.positive_number')
    end

    if source.range_number?
      min = source.min_number.presence
      max = source.max_number.presence

      if min && max
        hints << I18n.t('activerecord.attributes.champs/decimal_number_champ.hints.range.both', min: min, max: max)
      elsif min
        hints << I18n.t('activerecord.attributes.champs/decimal_number_champ.hints.range.min_only', min: min)
      elsif max
        hints << I18n.t('activerecord.attributes.champs/decimal_number_champ.hints.range.max_only', max: max)
      end
    end

    hints
  end

  def text_hints(source)
    hints = []
    character_limit = source.character_limit.presence&.to_i

    if character_limit&.positive?
      hints << I18n.t('activerecord.attributes.champs/textarea_champ.hints.recommended_size', size: character_limit)
    end

    hints
  end
end
