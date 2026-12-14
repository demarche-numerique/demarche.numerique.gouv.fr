# frozen_string_literal: true

class EditableChamp::CheckboxComponent < EditableChamp::EditableChampBaseComponent
  def dsfr_input_classname
    'fr-checkbox'
  end

  # The checkbox renders its description itself, after its label.
  def describedby_present? = @champ.description.present?
end
