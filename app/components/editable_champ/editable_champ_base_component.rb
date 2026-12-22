# frozen_string_literal: true

class EditableChamp::EditableChampBaseComponent < ApplicationComponent
  include Dsfr::InputErrorable
  include ChampAriaLabelledbyHelper

  attr_reader :attribute
  attr_reader :aria_labelledby_prefix
  attr_reader :row_number

  def initialize(form:, champ:, seen_at: nil, opts: {}, aria_labelledby_prefix: nil, row_number: nil)
    @form, @champ, @seen_at, @opts, @aria_labelledby_prefix, @row_number = form, champ, seen_at, opts, aria_labelledby_prefix, row_number
    @attribute = :value
  end

  def dsfr_champ_container
    :div
  end

  def dsfr_input_classname
    nil
  end

  def describedby_id
    @champ.describedby_id
  end

  # Whether the description block under describedby_id is rendered:
  # by ChampLabelComponent, which a champ without label does not render.
  def describedby_present?
    return @describedby_present if defined?(@describedby_present)

    @describedby_present = @champ.type_de_champ.has_label? && champ_label.describedby_present?
  end

  # The description block when rendered, then the messages group (errors, statuses)
  # that Dsfr::InputStatusMessageComponent always renders under error_id.
  def input_describedby
    token_list(*describedby_ids, @champ.error_id(:value))
  end

  # With suggestions, ChampLabelComponent renders the description and the automatic hints apart.
  def describedby_ids
    return [] if !describedby_present?
    return [describedby_id] if !suggestions?

    [(describedby_id if champ_label.description_present?), (@champ.hints_id if champ_label.hints_for_champ.any?)].compact
  end

  def labelledby_id_attr(label_id = nil)
    return {} if !@champ.in_repetition?

    { labelledby: labelledby_id(label_id) }
  end

  def fieldset_aria_opts
    if dsfr_champ_container == :fieldset
      labelledby = [champ_fieldset_legend_id(@champ), *describedby_ids]

      {
        aria: { labelledby: labelledby.join(' ') },
        role: 'group',
      }
    else
      {}
    end
  end

  private

  def suggestions?
    return @suggestions if defined?(@suggestions)

    @suggestions = EditableChamp::SuggestionsComponent.displayed?(@champ) { current_user }
  end

  def champ_label
    @champ_label ||= EditableChamp::ChampLabelComponent.new(form: @form, champ: @champ)
  end

  def select_options(selected:, label: t('views.components.select_list'))
    if selected.blank?
      { prompt: label, selected: '' }
    elsif @champ.mandatory?
      { prompt: label, selected: }
    else
      { include_blank: label, selected: }
    end
  end

  def labelledby_id(label_id = nil)
    return nil if !@champ.in_repetition?

    labelledby = []
    # in repetition, aria_labelledby_prefix is the fieldset legend id
    labelledby << @aria_labelledby_prefix if @aria_labelledby_prefix.present?
    # in a type de champ with a fieldset (ex: address), we add the fieldset legend id of the type de champ
    labelledby << champ_fieldset_legend_id(@champ) if dsfr_champ_container == :fieldset
    # we add the label id of the input
    labelledby << (label_id.presence || input_label_id(@champ))

    labelledby.join(' ')
  end
end
