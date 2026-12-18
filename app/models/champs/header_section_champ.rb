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

  # Whether its section takes room in a form: a condition hides its title only,
  # so the section shows as long as something it holds does.
  def section_visible?
    visible? || children.any? { it.header_section? ? it.section_visible? : it.visible? }
  end

  # its title keeps input_group_id
  def section_group_id
    "#{html_id}-section"
  end
end
