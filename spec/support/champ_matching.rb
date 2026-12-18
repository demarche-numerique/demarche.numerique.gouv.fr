# frozen_string_literal: true

module ChampMatchingSpecHelper
  def enable_champ_matching(*procedures)
    procedures.each { Flipper.enable(:champ_matching, ProcedureFlipperActor.new(it.id)) }
  end
end

RSpec.configure do |config|
  config.include ChampMatchingSpecHelper
end
