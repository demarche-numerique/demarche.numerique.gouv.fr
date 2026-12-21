# frozen_string_literal: true

# The foot of the card of a type de champ in the editor: its number, what moves
# or removes it, and what opens its properties. All it shows of where the type
# de champ sits: rendered again alone when only that changes.
class TypesDeChampEditor::CardFooterComponent < ApplicationComponent
  attr_reader :type_de_champ

  # a type de champ of the draft, laid out: it knows what it sits with
  # focused: the button of its properties takes the focus
  def initialize(type_de_champ:, focused: false)
    @type_de_champ = type_de_champ
    @focused = focused
  end

  # What takes the focus once a button has moved the type de champ: the button
  # again, or the one for the way back when it reached the end.
  def self.focus_after_move(type_de_champ, direction)
    way_on = direction == :up ? type_de_champ.previous_sibling : type_de_champ.next_sibling
    way_back = direction == :up ? :down : :up

    ActionView::RecordIdentifier.dom_id(type_de_champ, :"move_#{way_on ? direction : way_back}")
  end

  private

  delegate :revision, to: :type_de_champ
  delegate :procedure, to: :revision

  # among everything its block lists, whatever the header sections: the
  # form, the annotations or its repetition
  def number
    type_de_champ.flat_siblings.index(type_de_champ) + 1
  end

  def type_label
    t(type_de_champ.type_champ, scope: 'activerecord.attributes.type_de_champ.type_champs', app_name: APPLICATION_NAME)
  end

  def move_button(direction)
    title = t(".move_#{direction}_title.#{TypesDeChampEditor::SelectChampPositionComponent.moved(type_de_champ)}")

    button_to(
      send(:"move_#{direction}_admin_procedure_type_de_champ_path", procedure, type_de_champ.stable_id),
      method: :patch,
      id: dom_id(type_de_champ, :"move_#{direction}"),
      class: "fr-btn fr-btn--tertiary-no-outline fr-icon-arrow-#{direction}-line move-#{direction}",
      title:
    ) { tag.span(title, class: 'fr-sr-only') }
  end

  def properties_button_options
    {
      type: 'button',
      class: 'fr-btn fr-btn--tertiary-no-outline fr-icon-settings-5-line',
      title: t('.properties'),
      aria: { controls: TypesDeChampEditor::DrawerComponent::ID, expanded: false },
      data: {
        action: 'type-de-champ-drawer#load',
        type_de_champ_drawer_url_param: edit_admin_procedure_type_de_champ_path(procedure, type_de_champ.stable_id),
        type_de_champ_drawer_stable_id_param: type_de_champ.stable_id,
        controller: (@focused ? 'autofocus' : nil),
        type_de_champ_drawer_target: (@focused ? 'created' : nil),
      }.compact,
    }
  end

  def turbo_confirm
    if (prefilled_by = type_de_champ.prefilled_by_type_de_champ)
      t('.confirm_prefilled_removal', libelle: prefilled_by.libelle)
    else
      t('.confirm_removal')
    end
  end
end
