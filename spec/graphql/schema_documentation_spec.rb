# frozen_string_literal: true

# The schema documentation is published for integrators: every type, field, argument,
# input field and enum value needs a description (a deprecation reason stands in for one).
# The allowlist holds the gaps that predate this check, and may only shrink.
RSpec.describe API::V2::Schema do
  let(:allowlist_path) { Rails.root.join('spec/fixtures/files/graphql_undocumented.txt') }
  let(:allowlist) { allowlist_path.readlines(chomp: true).compact_blank }
  let(:undocumented) { undocumented_coordinates(GraphQL::Schema.from_definition(described_class.to_definition)) }

  it 'describes every schema member outside the allowlist' do
    aggregate_failures do
      missing = undocumented - allowlist
      expect(missing).to be_empty, "Add a description to:\n#{missing.join("\n")}"

      fixed = allowlist - undocumented
      expect(fixed).to be_empty, "Now documented, remove from #{allowlist_path.relative_path_from(Rails.root)}:\n#{fixed.join("\n")}"
    end
  end

  def undocumented_coordinates(schema)
    schema.types.each_value.flat_map do |type|
      next [] if type.introspection? || (type.kind.scalar? && type.default_scalar?)

      [[type.graphql_name, type], *members(type)]
        .filter_map { |coordinate, member| coordinate if member.description.blank? && member.try(:deprecation_reason).blank? }
    end.sort
  end

  def members(type)
    if type.kind.fields?
      type.fields.each_value.flat_map do |field|
        coordinate = "#{type.graphql_name}.#{field.graphql_name}"
        [[coordinate, field], *field.arguments.each_value.map { ["#{coordinate}(#{it.graphql_name}:)", it] }]
      end
    elsif type.kind.input_object?
      type.arguments.each_value.map { ["#{type.graphql_name}.#{it.graphql_name}", it] }
    elsif type.kind.enum?
      type.values.each_value.map { ["#{type.graphql_name}.#{it.graphql_name}", it] }
    else
      []
    end
  end
end
