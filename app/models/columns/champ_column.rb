# frozen_string_literal: true

class Columns::ChampColumn < Column
  # A number champ stores text: cast it, or "10" would sort before "9".
  NUMERIC_VALUE = Arel.sql("CASE WHEN champs.value ~ '^-?[0-9]+(\\.[0-9]+)?$' THEN champs.value::numeric END")

  attr_reader :stable_id, :tdc_type

  def initialize(procedure_id:, label:, stable_id:, tdc_type:, displayable: true, filterable: true, type: :text, options_for_select: [], mandatory:)
    @stable_id = stable_id
    @tdc_type = tdc_type
    column = tdc_type.in?(['departements', 'regions', 'pays']) ? :external_id : :value

    super(
      procedure_id:,
      table: 'type_de_champ',
      column:,
      label:,
      type:,
      displayable:,
      filterable:,
      options_for_select:,
      mandatory:
    )
  end

  def value(champ)
    return if champ.nil?

    # nominal case
    if champ.is_type?(@tdc_type)
      typed_value(champ)
    else
      cast_value(champ)
    end
  end

  def sorted_ids(dossiers, order, count:, **)
    ids = sorted_dossiers(dossiers, order).pluck(:id)
    if ids.size != count
      rest = dossiers.where.not(id: ids).order(id: order).pluck(:id)
      order == 'asc' ? ids + rest : rest + ids
    else
      ids
    end
  end

  def filtered_ids(dossiers, filter)
    case filter
    in { operator: 'before', value: Array }
      filtered_ids_before_value(dossiers, filter[:value])
    in { operator: 'after', value: Array }
      filtered_ids_after_value(dossiers, filter[:value])
    in { operator: 'between', value: Array }
      filtered_ids_for_date_range(dossiers, date_range(filter[:value]))
    in { operator: 'this_week' }
      filtered_ids_for_date_range(dossiers, Time.current.all_week)
    in { operator: 'this_month' }
      filtered_ids_for_date_range(dossiers, Time.current.all_month)
    in { operator: 'this_year' }
      filtered_ids_for_date_range(dossiers, Time.current.all_year)
    else
      filtered_ids_for_values(dossiers, filter[:value])
    end
  end

  def filtered_ids_before_value(dossiers, values)
    end_date = parse_datetime(values.first)

    return dossiers.ids if end_date.nil?

    filtered_ids_for_date_range(dossiers, ..end_date.beginning_of_day)
  end

  def filtered_ids_after_value(dossiers, values)
    start_date = parse_datetime(values.first)

    return dossiers.ids if start_date.nil?

    filtered_ids_for_date_range(dossiers, (start_date.end_of_day..))
  end

  def filtered_ids_for_date_range(dossiers, range)
    return dossiers.ids if range.begin.nil? && range.end.nil?

    relation = dossiers.with_type_de_champ(stable_id)
    relation.where(champs: { column => range_for_query(range) }).ids
  end

  def filtered_ids_for_values(dossiers, search_terms)
    return dossiers.ids unless search_terms.any?(&:present?)

    return dossiers.ids if both_checkbox_states?(search_terms)
    return dossiers.without_checked_champ(stable_id).ids if unchecked_search?(search_terms)
    return dossiers.without_filled_champ(stable_id).ids if not_filled_search?(search_terms)

    relation = dossiers.with_type_de_champ(stable_id)

    if type == :enum
      relation.where(champs: { column => search_terms }).ids
    elsif type == :enums
      # in a multiple drop down list, the value are stored as JSON array
      quoted_search_terms = search_terms.map(&:to_json)

      relation.filter_ilike(:champs, column, quoted_search_terms).ids
    else
      relation.filter_ilike(:champs, column, search_terms).ids
    end
  end

  # A checkbox only has two states for the instructeur, so asking for both is
  # asking for everyone. A yes_no also offers "non renseigné", so it is excluded.
  def both_checkbox_states?(search_terms)
    tdc_type == "checkbox" && search_terms.to_set == Set[Champs::BooleanChamp::TRUE_VALUE, Champs::BooleanChamp::FALSE_VALUE]
  end

  def unchecked_search?(search_terms)
    tdc_type == "checkbox" && search_terms == [Champs::BooleanChamp::FALSE_VALUE]
  end

  # NOT_FILLED_VALUE is the literal string 'nil', so this must stay away from the
  # text columns, where searching for "nil" has to remain a text search.
  def not_filled_search?(search_terms)
    type.in?([:boolean, :enum]) && search_terms == [Column::NOT_FILLED_VALUE]
  end

  def champ_column? = true

  def column_id = "type_de_champ/#{stable_id}"

  private

  def range_for_query(date_range)
    start_date = date_range.begin&.then { type == :date ? _1.to_date : _1 }&.iso8601
    end_date = date_range.end&.then { type == :date ? _1.to_date : _1 }&.iso8601

    start_date..end_date
  end

  def string_value(champ) = champ.public_send(column)

  def sorted_dossiers(dossiers, order)
    value = type.in?([:integer, :decimal]) ? NUMERIC_VALUE : Arel.sql('champs.value')
    dossiers.with_type_de_champ(stable_id).order(order == 'desc' ? value.desc : value.asc)
  end

  def typed_value(champ)
    value = string_value(champ)

    return if value.blank?

    case type
    when :boolean
      parse_boolean(value)
    when :integer
      value.to_i
    when :decimal
      value.to_f
    when :datetime
      parse_datetime(value)
    when :date
      parse_datetime(value)&.to_date
    when :enum
      value
    when :enums
      parse_enums(value)
    else
      value
    end
  end

  def cast_value(champ)
    value = string_value(champ)

    return if value.blank?

    from_type = champ.last_write_type_champ.to_sym
    to_type = @tdc_type.to_sym

    value = case from_type
    when :date, :datetime
      parse_datetime(value)
    when :multiple_drop_down_list
      parse_enums(value)
    when :checkbox, :yes_no
      parse_boolean(value)
    else
      value
    end

    return if value.blank?

    CAST[[from_type, to_type]]&.call(value)
  end

  CAST = {
    # text
    [:text, :textarea] => -> (v) { v },
    [:text, :formatted] => -> (v) { v },
    [:text, :email] => -> (v) { v },
    [:text, :phone] => -> (v) { v },
    [:text, :decimal_number] => -> (v) { v.to_f },
    [:text, :integer_number] => -> (v) { v.to_i },
    # textarea
    [:textarea, :text] => -> (v) { v },
    [:textarea, :formatted] => -> (v) { v },
    # formatted
    [:formatted, :textarea] => -> (v) { v },
    [:formatted, :text] => -> (v) { v },
    [:formatted, :email] => -> (v) { v },
    [:formatted, :phone] => -> (v) { v },
    # civilite
    [:civilite, :text] => -> (v) { v },
    [:civilite, :textarea] => -> (v) { v },
    [:civilite, :formatted] => -> (v) { v },
    # email
    [:email, :text] => -> (v) { v },
    [:email, :textarea] => -> (v) { v },
    [:email, :formatted] => -> (v) { v },
    # phone
    [:phone, :text] => -> (v) { v },
    [:phone, :textarea] => -> (v) { v },
    [:phone, :formatted] => -> (v) { v },
    # integer_number
    [:integer_number, :decimal_number] => -> (v) { v.to_f },
    [:integer_number, :text] => -> (v) { v.to_s },
    [:integer_number, :textarea] => -> (v) { v.to_s },
    [:integer_number, :formatted] => -> (v) { v.to_s },
    # decimal_number
    [:decimal_number, :integer_number] => -> (v) { v.to_i },
    [:decimal_number, :text] => -> (v) { v.to_s },
    [:decimal_number, :textarea] => -> (v) { v.to_s },
    [:decimal_number, :formatted] => -> (v) { v.to_s },
    # date
    [:date, :datetime] => -> (v) { v.to_datetime },
    [:date, :text] => -> (v) { I18n.l(v, format: :api) },
    [:date, :textarea] => -> (v) { I18n.l(v, format: :api) },
    [:date, :formatted] => -> (v) { I18n.l(v, format: :api) },
    # datetime
    [:datetime, :date] => -> (v) { v.to_date },
    [:datetime, :text] => -> (v) { I18n.l(v, format: :api_datetime) },
    [:datetime, :textarea] => -> (v) { I18n.l(v, format: :api_datetime) },
    [:datetime, :formatted] => -> (v) { I18n.l(v, format: :api_datetime) },
    # checkbox
    [:checkbox, :yes_no] => -> (v) { v },
    [:checkbox, :text] => -> (v) { v ? 'Oui' : 'Non' },
    [:checkbox, :textarea] => -> (v) { v ? 'Oui' : 'Non' },
    [:checkbox, :formatted] => -> (v) { v ? 'Oui' : 'Non' },
    # yes_no
    [:yes_no, :checkbox] => -> (v) { v },
    [:yes_no, :text] => -> (v) { v ? 'Oui' : 'Non' },
    [:yes_no, :textarea] => -> (v) { v ? 'Oui' : 'Non' },
    [:yes_no, :formatted] => -> (v) { v ? 'Oui' : 'Non' },
    # drop_down_list
    [:drop_down_list, :multiple_drop_down_list] => -> (v) { [v] },
    [:drop_down_list, :text] => -> (v) { v },
    [:drop_down_list, :textarea] => -> (v) { v },
    [:drop_down_list, :formatted] => -> (v) { v },
    # multiple_drop_down_list
    [:multiple_drop_down_list, :drop_down_list] => -> (v) { v.first },
    [:multiple_drop_down_list, :text] => -> (v) { v.join(', ') },
    [:multiple_drop_down_list, :textarea] => -> (v) { v.join("\n") },
    [:multiple_drop_down_list, :formatted] => -> (v) { v.join(', ') },
    # communes
    [:communes, :text] => -> (v) { v },
    [:communes, :textarea] => -> (v) { v },
    [:communes, :formatted] => -> (v) { v },
    # pre_rempli
    [:text, :pre_rempli] => -> (v) { v },
    [:textarea, :pre_rempli] => -> (v) { v },
    [:formatted, :pre_rempli] => -> (v) { v },
    [:drop_down_list, :pre_rempli] => -> (v) { v },
    [:pre_rempli, :text] => -> (v) { v },
    [:pre_rempli, :textarea] => -> (v) { v },
    [:pre_rempli, :formatted] => -> (v) { v },
    [:pre_rempli, :drop_down_list] => -> (v) { v },
  }

  def parse_boolean(value)
    case value
    when 'true', 'on', '1'
      true
    when 'false'
      false
    end
  end

  def parse_enums(value) = JSON.parse(value) rescue nil
end
