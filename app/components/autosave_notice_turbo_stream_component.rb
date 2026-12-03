# frozen_string_literal: true

class AutosaveNoticeTurboStreamComponent < ApplicationComponent
  attr_reader :label_scope, :target

  # target: the id of the element that shows the notice
  def initialize(success: true, label_scope: :form, target: 'autosave-notice')
    @success = success
    @label_scope = label_scope
    @target = target
  end

  def success? = @success

  def label
    success? ? t(".#{label_scope}.saved") : t(".#{label_scope}.error")
  end
end
