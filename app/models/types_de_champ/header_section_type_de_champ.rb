# frozen_string_literal: true

# Its level is its place in the tree (TypeDeChamp#level_in_block). An edit
# giving one moves it there (RevisionEditConcern).
class TypesDeChamp::HeaderSectionTypeDeChamp < TypeDeChamp
  def self.category = STRUCTURE
  def self.icon = 'fr-icon-heading'

  def fillable? = false
  def description_configurable? = false
  def has_label? = false
  def tags_for_template = [].freeze
end
