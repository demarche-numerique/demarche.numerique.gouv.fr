# frozen_string_literal: true

class TypeDeChamps::ConditionValidator < ActiveModel::EachValidator
  # Dans l’autre visibilité, seuls les champs hors répétition sont accessibles.
  # Dans la même visibilité, seuls les champs précédents peuvent être cités.
  def validate_each(procedure, collection, tdcs)
    return if tdcs.empty?

    tdcs.each_with_index do |tdc, tdc_index|
      next unless tdc.condition?

      upper_tdcs = if collection == :private_draft_type_de_champs
        procedure.draft_revision.public_root_type_de_champs
      else
        procedure.draft_revision.private_root_type_de_champs
      end

      upper_tdcs += tdcs.take(tdc_index)

      errors = Logic.errors(tdc.condition, upper_tdcs)
      next if errors.blank?

      procedure.errors.add(
        collection,
        procedure.errors.generate_message(collection, :invalid_condition, { value: tdc.libelle }),
        type_de_champ: tdc
      )
    end
  end
end
