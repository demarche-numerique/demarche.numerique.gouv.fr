# frozen_string_literal: true

class AddSectionConditionsEnabledToProcedures < ActiveRecord::Migration[8.1]
  def change
    # the procedures existing now keep the condition of a header section on its
    # title alone, the ones created from now on have it on the whole section
    add_column :procedures, :section_conditions_enabled, :boolean, default: false, null: false
    change_column_default :procedures, :section_conditions_enabled, from: false, to: true
  end
end
