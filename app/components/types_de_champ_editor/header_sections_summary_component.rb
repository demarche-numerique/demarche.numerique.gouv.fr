# frozen_string_literal: true

# The outline of the form or of the annotations, next to the editor: its header
# sections and its repetitions, each one listing its own, linked to their cards.
class TypesDeChampEditor::HeaderSectionsSummaryComponent < ApplicationComponent
  TITLE_ID = 'types-de-champ-summary-title'

  def initialize(procedure:, is_private:)
    @procedure = procedure
    @is_private = is_private
  end

  def call
    outline = list(@is_private ? draft_revision.private_type_de_champs : draft_revision.public_type_de_champs)

    tag.div(id: 'summary', class: 'fr-col-12 fr-col-md-3') do
      tag.nav(class: 'fr-sidemenu sticky fr-hidden fr-unhidden-md', aria: { labelledby: TITLE_ID }) do
        safe_join([tag.h2(t('.label'), id: TITLE_ID, class: 'fr-sidemenu__title'), outline || tag.p(t('.empty'), class: 'types-de-champ-summary__empty'), stats])
      end
    end
  end

  private

  def draft_revision = @procedure.draft_revision

  def stats
    flat = @is_private ? draft_revision.private_flat_type_de_champs : draft_revision.public_flat_type_de_champs
    sections, champs = flat.partition(&:header_section?)

    tag.p(class: 'types-de-champ-summary__stats') do
      safe_join([t('.champs_count', count: champs.size), t('.sections_count', count: sections.size)], ' · ')
    end
  end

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

    link_to("##{dom_id(type_de_champ, :type_de_champ_editor)}", class: 'fr-sidemenu__link') do
      safe_join([title, condition_icon(type_de_champ)].compact, ' ')
    end
  end

  def condition_icon(type_de_champ)
    return if type_de_champ.condition.blank?

    safe_join([
      tag.span(class: 'fr-icon-git-branch-line fr-icon--sm types-de-champ-summary__condition', aria: { hidden: true }),
      tag.span(t('.conditional'), class: 'fr-sr-only'),
    ])
  end
end
