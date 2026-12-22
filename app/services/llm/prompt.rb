# frozen_string_literal: true

module LLM
  # The texts sent to the model for one rule at one version, read from config/llm_prompts.
  # A committed version never changes: a new prompt is a new file. The improver fills each {{name}}.
  class Prompt
    DIR = Rails.root.join('config/llm_prompts')
    DEFAULT_VERSION = 'v1'
    PLACEHOLDER = /\{\{(\w+)\}\}/

    attr_reader :rule, :version

    def self.load(rule, version = DEFAULT_VERSION)
      @loaded ||= Concurrent::Map.new
      @loaded.compute_if_absent([rule, version]) { new(rule, version) }
    end

    def initialize(rule, version)
      @rule = rule
      @version = version
      @data = YAML.safe_load_file(DIR.join(rule, "#{version}.yml")).freeze
    end

    def text(*keys, **values)
      @data.dig(*keys.map(&:to_s)).gsub(PLACEHOLDER) { values.fetch(Regexp.last_match(1).to_sym).to_s }
    end

    def key?(key) = @data.key?(key.to_s)

    def [](key) = @data.fetch(key.to_s)

    def tool = self['tool'].deep_symbolize_keys

    def common = self.class.load('common', self['common'])
  end
end
