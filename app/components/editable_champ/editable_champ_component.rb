# frozen_string_literal: true

class EditableChamp::EditableChampComponent < ApplicationComponent
  include ChampAriaLabelledbyHelper

  # force_server_value: the morph keeps what the usager typed in an input, unless the server just wrote the value itself.
  def initialize(form:, champ:, seen_at: nil, row_number: nil, force_server_value: false)
    @form, @champ, @seen_at, @row_number, @force_server_value = form, champ, seen_at, row_number, force_server_value
    @attribute = :value
  end

  def render? = !@champ.hidden_from_usager?

  def champ_component
    @champ_component ||= component_class.new(form: @form, champ: @champ, seen_at: @seen_at, aria_labelledby_prefix: aria_labelledby_prefix, row_number: row_number_if_in_repetition, opts: force_server_value_opts)
  end

  def parent_fieldset_legend_id
    "#{repetition_type_de_champ.html_id}-legend"
  end

  def fieldset_legend_id
    "#{repetition_type_de_champ.html_id(@champ.row_id)}-legend"
  end

  def aria_labelledby_prefix
    return "" if !number_of_siblings_if_in_repetition

    number_of_siblings_if_in_repetition > 1 ? fieldset_legend_id : parent_fieldset_legend_id
  end

  def number_of_siblings_if_in_repetition
    return if !@champ.in_repetition?

    @number_of_siblings_if_in_repetition ||= repetition_type_de_champ.flat_children.count
  end

  def row_number_if_in_repetition
    return if !@champ.in_repetition? || number_of_siblings_if_in_repetition > 1

    @row_number_if_in_repetition ||= begin
      row_ids = @champ.enclosing_repetition.row_ids
      row_ids.find_index(@champ.row_id)&.+ 1
    end
  end

  private

  def repetition_type_de_champ = @champ.type_de_champ.enclosing_repetition

  def component_class
    if @champ.france_connect?
      EditableChamp::FranceConnectChampBaseComponent
    else
      "EditableChamp::#{@champ.type_champ.camelcase}Component".constantize
    end
  end

  def html_options
    {
      class: class_names(
        {
          'editable-champ': true,
          "editable-champ-#{@champ.type_champ}": true,
          champ_component.dsfr_group_classname => true,
        }.merge(champ_component.input_group_error_class_names)
      ),
      data: { controller: stimulus_controller, **data_dependent_conditions, **stimulus_values },
    }
      .deep_merge(champ_component.fieldset_aria_opts)
      .deep_merge(champ_component.fieldset_error_opts)
  end

  def fieldset_element_attributes
    attributes = {
      id: @champ.input_group_id,
      "hidden": !@champ.visible?,
    }
    if @champ.prefilled?
      attributes[:data] = { turbo_force: :server }
    end
    attributes
  end

  # On the input only: the hints keep what the browser rewrote (date-input-hint).
  def force_server_value_opts = @force_server_value ? { data: { turbo_force: :server } } : {}

  def stimulus_values
    if @champ.pending?
      {
        turbo_poll_url_value:,
        turbo_poll_interval_value: 2_000,
        turbo_poll_strategy_value: 'fixed',
      }
    else
      {}
    end
  end

  def turbo_poll_url_value
    if @champ.private?
      annotation_instructeur_dossier_path(@champ.dossier.procedure, @champ.dossier, @champ.public_id)
    elsif @champ.dossier.instructeur_buffer_stream?
      champ_instructeur_dossier_path(@champ.dossier.procedure, @champ.dossier, @champ.public_id)
    else
      champ_dossier_path(@champ.dossier, @champ.public_id)
    end
  end

  def stimulus_controller
    if autosave_enabled?
      # This is an editable champ. Lets find what controllers it might need.
      controllers = ['autosave']

      if @champ.pending?
        controllers << 'turbo-poll'
      end

      controllers.join(' ')
    end
  end

  def data_dependent_conditions
    if @champ.used_by_a_form_condition?
      { "dependent-conditions": "true" }
    else
      {}
    end
  end

  def autosave_enabled?
    !@champ.carte? && !@champ.repetition? && @champ.fillable?
  end
end
