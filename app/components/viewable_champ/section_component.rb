# frozen_string_literal: true

# The champs at the top of a form, of a repetition row or of a header section:
# each header section among them is a section of its own, but the ones standing
# in for the title of a later section, which show above it.
class ViewableChamp::SectionComponent < ApplicationComponent
  include ApplicationHelper

  def initialize(champs:, header_section: nil, demande_seen_at:, profile:)
    @champs = champs.reject { it.header_section? && it.alternate_heading? }
    @header_section, @demande_seen_at, @profile = header_section, demande_seen_at, profile
  end

  # Shown while a title or something it holds shows: a hidden section can hold
  # champs an instructeur still sees (Dossiers::ChampsRowsShowComponent#visible?).
  def render?
    header_section.nil? || headings.any?(&:visible?) || content?
  end

  private

  attr_reader :header_section

  def content?
    return @content if defined?(@content)

    @content = parts.any?(&:render?)
  end

  # its title, after the ones standing in for it (TypeDeChamp#alternate_headings)
  def headings
    [*header_section.alternate_headings, header_section]
  end

  # its own title, or else the one standing in for it
  def shown_heading
    [header_section, *header_section.alternate_headings].find(&:visible?) || header_section
  end

  def section_id
    @section_id ||= header_section ? dom_id(header_section, :content) : SecureRandom.uuid
  end

  # In the order of the form: each run of champs as rows, each header section
  # as a section of its own.
  def parts
    @parts ||= @champs.slice_when { |champ, next_champ| champ.header_section? || next_champ.header_section? }.map do |run|
      if run.first.header_section?
        ViewableChamp::SectionComponent.new(champs: run.first.children, header_section: run.first, demande_seen_at: @demande_seen_at, profile: @profile)
      else
        Dossiers::ChampsRowsShowComponent.new(champs: run, seen_at: @demande_seen_at, profile: @profile, repetition_heading_level:)
      end
    end
  end

  def reset_tag_for_depth
    return if header_section.nil?

    "reset-h#{header_section.level + 1}"
  end

  def first_level?
    return if header_section.nil?

    header_section.level == 1
  end

  def repetition_heading_level
    relative_level = header_section ? header_section.level : 1
    # there are 2 levels of heading before the repetition heading
    [relative_level + 2, 6].min
  end
end
