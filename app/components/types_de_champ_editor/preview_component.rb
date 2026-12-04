# frozen_string_literal: true

# How a type de champ will look to who fills it: its libelle, its description
# and the outline of its input. An outline only: nothing in it can be filled,
# and assistive technologies read the libelle, the description and the choices.
class TypesDeChampEditor::PreviewComponent < ApplicationComponent
  MAX_CHOICES = Champs::DropDownListChamp::THRESHOLD_NB_OPTIONS_AS_RADIO

  SHAPES = {
    header_section: :title,
    explication: :explication,
    repetition: :label,
    textarea: :textarea,
    integer_number: :short_input,
    decimal_number: :short_input,
    date: :short_input,
    datetime: :short_input,
    phone: :short_input,
    checkbox: :checkbox,
    yes_no: :choices,
    civilite: :choices,
    drop_down_list: :choices,
    multiple_drop_down_list: :choices,
    linked_drop_down_list: :linked_selects,
    departements: :select,
    regions: :select,
    pays: :select,
    piece_justificative: :file,
    titre_identite: :file,
    carte: :map,
  }.freeze

  def initialize(type_de_champ:)
    @type_de_champ = type_de_champ
  end

  # streams render it again: an edit can change the number of another header section
  def id = dom_id(type_de_champ, :preview)

  private

  attr_reader :type_de_champ

  def shape
    return :automatic if type_de_champ.france_connect?

    SHAPES.fetch(type_de_champ.type_champ.to_sym, :input)
  end

  def mandatory?
    type_de_champ.fillable? && type_de_champ.mandatory?
  end

  def title
    type_de_champ.libelle.present? ? type_de_champ.numbered_libelle : t('.no_libelle')
  end

  # a level reads at a glance: a quarter of a rem apart, down to just above a libellé
  def title_class
    { 1 => 'fr-h3', 2 => 'fr-h4' }.fetch(type_de_champ.header_section_level_value, 'fr-h6')
  end

  # a single choice is made among radios, several among checkboxes
  def choice_kind
    type_de_champ.multiple_drop_down_list? ? :checkbox : :radio
  end

  def choices
    @choices ||= case type_de_champ.type_champ
    when 'yes_no'
      [t('utils.yes'), t('utils.no')]
    when 'civilite'
      [Individual::GENDER_FEMALE, Individual::GENDER_MALE]
    else
      type_de_champ.drop_down_options + (type_de_champ.drop_down_list? && type_de_champ.drop_down_other? ? [t('.other')] : [])
    end
  end

  # the usager gets a menu past a handful of choices
  def choices_as_select?
    choices_count > MAX_CHOICES
  end

  # The items of a reference dataset are counted, not read: there can be
  # thousands, for the outline of a menu.
  def choices_count
    @choices_count ||= choices_from_referentiel? ? type_de_champ.referentiel&.items&.count.to_i : choices.size
  end

  def choices_from_referentiel?
    (type_de_champ.drop_down_list? || type_de_champ.multiple_drop_down_list?) && type_de_champ.drop_down_advanced?
  end
end
