# frozen_string_literal: true

# A DSFR modal docked to the right edge of the window, as tall as it.
# The dialog's aria-labelledby points to SidePanelComponent.title_id(id): the
# title slot renders an h2 with it, a panel whose title arrives later (turbo
# frame) leaves the slot empty and renders an h2.fr-modal__title with that id itself.
# Extra keyword arguments are deep-merged into the dialog's attributes.
class Dsfr::SidePanelComponent < ApplicationComponent
  SIZES = {
    sm: 'fr-col-md-4',
    lg: nil,
  }.freeze

  renders_one :title

  def self.title_id(id) = "#{id}-title"

  def initialize(id:, size: :sm, **html_attributes)
    raise ArgumentError, "unknown side panel size: #{size}" unless SIZES.key?(size)

    @id = id
    @size = size
    @html_attributes = html_attributes
  end

  private

  attr_reader :id

  def title_id = self.class.title_id(id)

  def column_class = class_names('fr-col-12', SIZES.fetch(@size), 'side-panel__column')

  def dialog_attributes
    { role: 'dialog' }
      .deep_merge(@html_attributes)
      .deep_merge(id:, aria: { labelledby: title_id })
      .merge(class: class_names('fr-modal', 'side-panel', "side-panel--#{@size}", @html_attributes[:class]))
  end
end
