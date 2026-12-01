# frozen_string_literal: true

class TypesDeChamp::HeaderSectionTypeDeChamp < TypeDeChamp
  def self.category = STRUCTURE
  def self.icon = 'fr-icon-heading'

  # Not stored: its level is its place in the tree. An edit giving one moves
  # it there (RevisionEditConcern).
  attr_accessor :header_section_level

  def fillable? = false
  def description_configurable? = false
  def has_label? = false
  def tags_for_template = [].freeze

  def header_section_level_value
    if header_section_level.presence
      header_section_level.to_i
    else
      1
    end
  end
end
