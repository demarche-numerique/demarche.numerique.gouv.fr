# frozen_string_literal: true

# The outline of the form or of the annotations, next to the editor: its header
# sections and its repetitions, each one listing its own, linked to their cards.
class TypesDeChampEditor::HeaderSectionsSummaryComponent < ApplicationComponent
  def initialize(procedure:, is_private:)
    @procedure = procedure
    @is_private = is_private
  end

  def call
    outline = list(@is_private ? draft_revision.private_type_de_champs : draft_revision.public_type_de_champs)

    tag.div(id: 'summary', class: class_names('fr-col-12 fr-col-md-3': outline.present?)) do
      tag.nav(outline, class: 'fr-sidemenu sticky fr-hidden fr-unhidden-md', aria: { label: t('.label') }) if outline
    end
  end

  private

  def draft_revision = @procedure.draft_revision

  # nil when none of them is listed
  def list(type_de_champs)
    listed = type_de_champs.filter { it.header_section? || it.repetition? }
    return if listed.empty?

    tag.ul(class: 'fr-sidemenu__list') do
      safe_join(listed.map { |type_de_champ| tag.li(safe_join([link(type_de_champ), list(type_de_champ.children)]), class: 'fr-sidemenu__item') })
    end
  end

  def link(type_de_champ)
    title = type_de_champ.header_section? ? type_de_champ.numbered_libelle : type_de_champ.libelle

    link_to(title, "##{dom_id(type_de_champ, :type_de_champ_editor)}", class: 'fr-sidemenu__link')
  end
end
