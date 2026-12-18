# frozen_string_literal: true

module ChampConditionalConcern
  extend ActiveSupport::Concern

  def conditional?
    type_de_champ.read_attribute_before_type_cast('condition').present?
  end

  # displayed under a condition: its own, or the one of what hides it with itself
  def conditional_display?
    conditional? || hiding_parent&.conditional_display? || false
  end

  def used_by_a_form_condition?
    dossier.revision.dependent_conditions(type_de_champ).any?
  end

  def used_by_a_condition? = dossier.revision.used_by_a_condition?(type_de_champ)

  def visible?
    # Huge gain perf for cascade conditions
    return @visible if instance_variable_defined? :@visible
    # Asked again while it is being worked out: conditions that hang on each
    # other, through what holds their champs or not. Nothing of the loop shows.
    return false if @visible_asked

    begin
      @visible_asked = true

      return false if parent_hidden?

      @visible = if conditional?
        type_de_champ.condition.compute(champs_for_condition)
      else
        true
      end
    ensure
      @visible_asked = false
    end
  end

  # Whether what it holds shows: with itself or, for a header section, with one
  # of the titles standing in for its own (TypeDeChamp#alternate_headings).
  def content_visible?
    visible? || alternate_headings.any?(&:visible?)
  end

  # the titles shown in its legend ahead of its own (TypeDeChamp#alternate_headings)
  def alternate_headings
    return [] if !header_section?

    type_de_champ.alternate_headings.map { dossier.champ(it.public_id(row_id)) }
  end

  def submitted_filled?
    return false if dossier.submitted_revision_id.blank?
    return false if dossier.submitted_revision_id == dossier.revision_id

    !type_de_champ.champ_blank?(self)
  end

  def reset_visible # recompute after a dossier update
    remove_instance_variable :@visible if instance_variable_defined? :@visible
    remove_instance_variable :@champs_for_condition if instance_variable_defined? :@champs_for_condition
  end

  private

  def champs_for_condition
    dossier.champs_for_row(row_id)
  end

  def parent_hidden?
    hiding_parent&.content_visible? == false
  end

  # What hides it with itself: the repetition holding it. And the header
  # section holding it, on a procedure that reads the condition of a header
  # section as the one of its whole section (section_conditions_enabled).
  def hiding_parent
    if dossier.procedure.section_conditions_enabled?
      parent if in_section? || in_repetition?
    elsif in_repetition?
      enclosing_repetition
    end
  end
end
