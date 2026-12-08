# frozen_string_literal: true

require "rails_helper"

module Maintenance
  RSpec.describe T20261208RemoveGeneralizedFlipperFeaturesTask do
    let(:gates) { Flipper::Adapters::ActiveRecord::Gate }

    before do
      @previous_flipper = Flipper.instance
      Flipper.instance = Flipper.new(Flipper::Adapters::ActiveRecord.new)
    end

    after { Flipper.instance = @previous_flipper }

    it 'never targets a flag the code still declares' do
      declared = Rails.root.join('config/initializers/flipper.rb').read
        .scan(/^\s*:(\w+),?\s*$/).flatten

      expect(described_class::OBSOLETE_FEATURES.map(&:to_s) & declared).to be_empty
    end

    it 'removes a fully enabled flag and its gates' do
      Flipper.enable(:session_registry)

      expect { described_class.process(:session_registry) }
        .to change { gates.where(feature_key: 'session_registry').count }.to(0)
      expect(Flipper.features.map(&:key)).not_to include('session_registry')
    end
  end
end
