# frozen_string_literal: true

# On a procedure created before the condition of a header section became the
# one of its whole section: says so in the editor, and lets the administrateur
# switch, for good (Procedure#enable_section_conditions).
class Procedure::LegacySectionConditionsNoticeComponent < ApplicationComponent
  MODAL_ID = 'enable-section-conditions'

  def initialize(procedure:)
    @procedure = procedure
  end

  # nothing to say to a form without a header section
  def render?
    !procedure.section_conditions_enabled? && procedure.draft_type_de_champs.any?(&:header_section?)
  end

  private

  attr_reader :procedure
end
