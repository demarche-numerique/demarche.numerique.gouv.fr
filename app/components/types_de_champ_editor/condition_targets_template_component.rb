# frozen_string_literal: true

# The public champs of the form in document order, rendered once at the bottom
# of the editor, hidden: the condition-targets-template controller fills the
# list of targets of a condition row from it, which the row renders with its
# chosen target only (Conditions::ChampsConditionsComponent). Each champ tells
# its repetition, so that the controller picks the ones above a champ, and the
# header sections tell where the groups of targets start. Once a stream brought
# it again, the condition-targets-libelles controller copies its libelles into
# the lists of the page.
class TypesDeChampEditor::ConditionTargetsTemplateComponent < ApplicationComponent
  include Logic

  ID = 'condition-targets-template'

  # target: the value a condition row submits, for a champ it may cite
  Entry = Data.define(:stable_id, :repetition, :libelle, :target, :section) do
    def option_options
      data = { stable_id:, repetition:, section: (true if section) }
      target ? { value: target, data: } : { disabled: true, data: }
    end

    def text = (libelle if target || section)
  end

  def initialize(revision:)
    @revision = revision
  end

  private

  def entries
    @entries ||= @revision.public_flat_type_de_champs.map do |tdc|
      Entry.new(
        stable_id: tdc.stable_id,
        repetition: tdc.enclosing_repetition&.stable_id,
        libelle: tdc.libelle,
        target: (champ_value(tdc.stable_id).to_json if tdc.conditionable?),
        section: Conditions::ConditionsComponent.top_section?(tdc)
      )
    end
  end

  # Changes with what the list holds: a row filled in from a former list fills
  # itself in again.
  def version
    @version ||= Digest::SHA256.hexdigest(entries.map(&:to_h).to_json).first(12)
  end
end
