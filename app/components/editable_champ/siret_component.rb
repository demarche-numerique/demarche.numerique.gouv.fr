# frozen_string_literal: true

class EditableChamp::SiretComponent < EditableChamp::EditableChampBaseComponent
  include EtablissementHelper

  def initialize(form:, champ:, seen_at: nil, opts: {}, aria_labelledby_prefix: nil, row_number: nil)
    super
  end

  def dsfr_input_classname
    'fr-input'
  end
end
