# frozen_string_literal: true

# The "Type de champ" menu of a field in the procedure editor: the types
# listed where the field sits, grouped by category, with the ones the revision
# refuses greyed out (RevisionEditConcern#accepted_type_champs).
class TypesDeChampEditor::TypeDeChampSelectorComponent < ApplicationComponent
  def initialize(type_de_champ:, form:)
    @type_de_champ = type_de_champ
    @form = form
  end

  # The types a menu of the editor lists: the ones the procedure has, on a side
  # of the form, a repetition holding only some.
  def self.available_types(procedure:, private:, repetition:)
    TypeDeChamp.type_champ_classes
      .filter { it.feature_flag.nil? || procedure.feature_enabled?(it.feature_flag) }
      .filter { !repetition || it.allowed_in_repetition? }
      .filter { private ? !it.public_only? : !it.private_only? }
  end

  # by category, in the order of the menu
  def self.sections(types)
    types
      .sort_by(&:menu_position)
      .group_by(&:category)
      .map do |category, klasses|
        {
          id: category,
          label: I18n.t(category, scope: 'activerecord.attributes.type_de_champ.categorie'),
          items: klasses.map do |klass|
            { value: klass.menu_value, label: I18n.t(klass.menu_value, scope: 'activerecord.attributes.type_de_champ.type_champs', app_name: APPLICATION_NAME), icon: klass.icon }
          end.uniq,
        }
      end
  end

  private

  attr_reader :type_de_champ, :form

  delegate :revision, to: :type_de_champ
  delegate :procedure, to: :revision

  def trigger_id = dom_id(type_de_champ, :type_champ)
  def label_id = dom_id(type_de_champ, :type_champ_label)

  def select_props
    {
      name: form.field_name(:type_champ),
      value: type_de_champ.class.menu_value,
      sections:,
      disabledKeys: disabled_keys,
      isDisabled: disabled?,
      triggerId: trigger_id,
      labelId: label_id,
    }
  end

  def sections = self.class.sections(available_types)

  def disabled_keys
    available_types
      .reject { accepted_type_champs.include?(it.sti_name) }
      .map(&:menu_value)
      .uniq
  end

  def available_types
    @available_types ||= self.class.available_types(procedure:, private: type_de_champ.private?, repetition: type_de_champ.in_repetition?)
  end

  # what the revision lets it become: the menu greys out the rest
  def accepted_type_champs
    @accepted_type_champs ||= revision.accepted_type_champs(type_de_champ)
  end

  def disabled?
    type_de_champ.type_champ_locked? || accepted_type_champs.size == 1
  end
end
