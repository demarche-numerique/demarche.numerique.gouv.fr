# frozen_string_literal: true

class Champs::HeaderSectionChamp < ChampData
  include ChampContainerConcern

  def search_terms
    # The user cannot enter any information here so it doesn’t make much sense to search
  end

  # the champs of a header section within a repetition are those of its row
  def children
    dossier.champ_layout.children(self)
  end

  # the titles shown in its legend ahead of its own (TypeDeChamp#alternate_headings)
  def alternate_headings
    type_de_champ.alternate_headings.map { dossier.champ(it.public_id(row_id)) }
  end

  # a title standing in for the one of a later section: it shows in the legend
  # of that section, and heads no section of its own
  def alternate_heading?
    type_de_champ.alternate_heading_for.present?
  end

  # Whether its section takes room in a form: a title shows in its legend or,
  # as a condition hides a title only, something it holds shows.
  def section_visible?
    visible? || alternate_headings.any?(&:visible?) || children.any? { it.header_section? ? it.section_visible? : it.visible? }
  end

  # its title keeps input_group_id
  def section_group_id
    "#{html_id}-section"
  end
end
