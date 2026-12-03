# frozen_string_literal: true

# What a type de champ can be set to do beyond its libelle and description:
# the fields its type defines, within the form of the type de champ.
class TypesDeChampEditor::OptionsComponent < ApplicationComponent
  # only: the card lays the options out in two places, the ones that take the
  # width of the card (:row) under the others (:column)
  def initialize(type_de_champ:, form:, errors: '', only: nil)
    @type_de_champ = type_de_champ
    @form = form
    @errors = errors
    @only = only
  end

  private

  attr_reader :type_de_champ, :form

  delegate :revision, to: :type_de_champ
  delegate :procedure, to: :revision

  def part?(part)
    @only.nil? || @only == part
  end

  def notice_explicative_options
    {
      attached_file: type_de_champ.notice_explicative,
      auto_attach_url: helpers.auto_attach_url(type_de_champ, procedure_id: procedure.id),
      view_as: :download,
    }
  end

  def options_for_character_limit
    options = [[t('.character_limit.unlimited'), nil]]

    (400..900).step(100).to_a.concat((1000..10000).step(1000).to_a).each do |limit|
      options << [t('.character_limit.limit', limit: limit.to_fs(:delimited)), limit]
    end

    options
  end

  def prefill_with_france_connect_information_locked_by_sibling?
    return false if type_de_champ.date? && type_de_champ.prefill_with_france_connect_information?

    revision.type_de_champs.any? do |tdc|
      tdc.date? && tdc.prefill_with_france_connect_information? && tdc.id != type_de_champ.id
    end
  end
end
