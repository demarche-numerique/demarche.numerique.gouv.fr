# frozen_string_literal: true

# What stands against a type de champ, in its card. Streams render it again
# for every card: an edit can settle or raise an error on another one.
class TypesDeChampEditor::CardErrorsComponent < ApplicationComponent
  def initialize(messages:)
    @messages = messages
  end

  def render? = @messages.present?
end
