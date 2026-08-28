# frozen_string_literal: true

# Every geographic champ (departement, commune, EPCI, address) resolves to a
# departement code, and a region is a fixed set of departements, so what it
# can hold is a set of departement codes. Expanding regions onto that
# common alphabet is what makes `en Bretagne and à Paris` a plain empty set
# intersection, with no knowledge of the geography left in the check.
class Logic::PossibleValues::Geo < Data.define(:codes)
  DEPARTEMENT_OPERATORS = [Logic::Eq, Logic::NotEq, Logic::InDepartementOperator, Logic::NotInDepartementOperator].map(&:name)
  REGION_OPERATORS = [Logic::InRegionOperator, Logic::NotInRegionOperator].map(&:name)
  MAX_LISTED = 6

  def initialize(codes: APIGeoService.departements.map { it[:code] }) = super(codes: codes.to_set)

  def empty? = codes.empty?

  def union(other) = other.is_a?(self.class) ? self.class.new(codes | other.codes) : nil

  # As enumerated
  def sort_key = [0]

  # Whole regions by name, the remaining departements one by one, or just how
  # many when there are too many to list.
  def to_s(_type_de_champ = nil)
    return I18n.t('logic.possible_values.geo.all') if codes == self.class.new.codes

    remaining = codes.dup
    regions = APIGeoService.regions.filter_map do |region|
      departements = departements_in_region(region[:code])
      next if departements.empty? || !departements.all? { remaining.include?(it) }

      remaining -= departements
      region[:name]
    end

    return I18n.t('logic.possible_values.geo.count', count: codes.size) if regions.size + remaining.size > MAX_LISTED

    (regions + remaining.sort.map { "#{it} – #{APIGeoService.departement_name(it)}" }).join(', ')
  end

  # Every departement the comparisons mention on its own, the rest of every region
  # they mention, and all the other departements together; each split again by
  # the answers of another operator (left by a type change), which may tell any
  # departements apart.
  def regions(comparisons)
    departements = mentioned(comparisons, DEPARTEMENT_OPERATORS)
    regions = mentioned(comparisons, REGION_OPERATORS)

    singletons = departements.map { self.class.new(codes & [it]) }
    by_region = regions.map { self.class.new((codes & departements_in_region(it)) - departements) }
    rest = self.class.new(codes - departements - regions.flat_map { departements_in_region(it) })

    [*singletons, *by_region, rest].reject(&:empty?).flat_map { split(it, foreign(comparisons)) }
  end

  def max_regions(comparisons)
    return codes.size if foreign(comparisons).any?

    [mentioned(comparisons, DEPARTEMENT_OPERATORS).size + mentioned(comparisons, REGION_OPERATORS).size + 1, codes.size].min
  end

  def limits = nil

  def restrict(operator_class, value)
    case operator_class.name
    when Logic::Eq.name, Logic::InDepartementOperator.name then self.class.new(codes & [value])
    when Logic::NotEq.name, Logic::NotInDepartementOperator.name then self.class.new(codes - [value])
    when Logic::InRegionOperator.name then self.class.new(codes & departements_in_region(value))
    when Logic::NotInRegionOperator.name then self.class.new(codes - departements_in_region(value))
    else self.class.new(codes.filter { Logic::PossibleValues.computes?(operator_class, it, value) })
    end
  end

  private

  # Departements and regions are counted apart: a code can name one of each
  # (75 is Paris as a departement, Nouvelle-Aquitaine as a region).
  def foreign(comparisons) = comparisons.reject { DEPARTEMENT_OPERATORS.include?(it.first.name) || REGION_OPERATORS.include?(it.first.name) }

  def split(region, comparisons)
    return [region] if comparisons.empty?

    region.codes.group_by { |code| comparisons.map { |operator_class, value| Logic::PossibleValues.computes?(operator_class, code, value) } }.values.map { self.class.new(it) }
  end

  def mentioned(comparisons, operators) = comparisons.filter { operators.include?(it.first.name) }.map(&:last).uniq

  def departements_in_region(region_code) = APIGeoService.departements_by_region.fetch(region_code, [])
end
