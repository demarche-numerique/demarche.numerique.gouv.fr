# frozen_string_literal: true

class EditableChamp::LinkedDropDownListComponent < EditableChamp::EditableChampBaseComponent
  def dsfr_champ_container
    :div
  end

  def render?
    @champ.drop_down_options.any?
  end

  # No label at the type de champ level, but the primary select renders ChampLabelComponent itself.
  def describedby_present?
    return @describedby_present if defined?(@describedby_present)

    @describedby_present = champ_label_describedby_present?
  end

  def secondary_describedby
    token_list(("#{describedby_id}-secondary" if @champ.drop_down_secondary_description.present?), @champ.error_id(:value))
  end
end
