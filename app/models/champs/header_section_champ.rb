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

  # a title standing in for the one of a later section: it shows in the legend
  # of that section, and heads no section of its own
  def alternate_heading?
    type_de_champ.alternate_heading_for.present?
  end

  # Whether its section takes room in a form: a title shows in its legend, or
  # something it holds does, where a condition hides the title only.
  def section_visible?
    content_visible? || children.any? { it.header_section? ? it.section_visible? : it.visible? }
  end

  # its title keeps input_group_id
  def section_group_id
    "#{html_id}-section"
  end
end
