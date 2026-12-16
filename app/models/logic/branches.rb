# frozen_string_literal: true

# Enumerates the ways a form can unfold: which champs are displayed for which
# fillings of the champs the conditions target.
#
# Conditional champs linked by the champs they target form clusters; clusters
# share no source, so their branches are independent of one another. A source
# is a champ as an comparison reads it, its value or one of its columns; within a
# cluster, every source is split into the regions its comparisons tell apart (see
# Logic::PossibleValues#regions), plus blank when the champ can be left so; a branch
# is a choice of one region per source, and lists the champs it displays. A champ
# is displayed when its condition holds, a comparison on a champ that is itself
# hidden, blank or gone from the form being false, as is one Logic::PossibleValues
# cannot interpret (still being written, or comparing two champs).
#
# A champ in a repeatable block is read by the champs of its row only, any
# other comparison on it being false, and is displayed only with its block.
# Rows are filled one by one, so a cluster within the rows of a block (its
# `block`) is enumerated on its own, the block taken as displayed: callers
# weigh it by the block. A champ in a block reading champs outside it joins
# their cluster, along with its block.
#
# A cluster with more branches than MAX_BRANCHES is left unenumerated
# (`branches` is nil): callers fall back to bounds.
class Logic::Branches
  MAX_BRANCHES = 10_000

  # `term` is the Logic::ChampValue or Logic::ChampColumnValue the comparisons use.
  Source = Data.define(:type_de_champ, :term) do
    # An optional champ can be left blank, except a checkbox: left alone, it
    # is saved unchecked, as `false`.
    def blankable? = !type_de_champ.mandatory? && !type_de_champ.checkbox?

    # A mandatory checkbox cannot be submitted unchecked.
    def checked? = type_de_champ.mandatory? && type_de_champ.checkbox?

    def libelle = term.to_s([type_de_champ])
  end

  # `regions` maps every source term of the cluster to a region.
  Branch = Data.define(:regions, :visible)

  # `block` is the repeatable block within the rows of which the cluster
  # lies, nil for one reading the rest of the form.
  Cluster = Data.define(:sources, :members, :branches, :block) do
    def capped? = branches.nil?
  end

  def initialize(type_de_champs)
    @type_de_champs = type_de_champs
    @by_stable_id = type_de_champs.index_by(&:stable_id)
    @block_ids = block_ids
    @conditional_type_de_champs = type_de_champs.filter(&:condition?)
    @conditional = @conditional_type_de_champs.map(&:stable_id).to_set
    @holding = Hash.new { |holding, term| holding[term] = {}.compare_by_identity }
  end

  def clusters
    @clusters ||= components.map { cluster(it) }
  end

  private

  # The stable id of the repeatable block of every champ in one
  def block_ids
    @type_de_champs.filter(&:repetition?).each_with_object({}) do |block, block_ids|
      block.flat_children.each { block_ids[it.stable_id] = block.stable_id }
    end
  end

  def readable?(stable_id, reader) = @block_ids[stable_id].nil? || @block_ids[stable_id] == @block_ids[reader.stable_id]

  # The comparisons of a member's condition that can hold
  def comparisons_of(member)
    @comparisons_of ||= {}
    @comparisons_of[member.stable_id] ||= member.condition.terms.filter { it.checkable? && readable?(it.left.stable_id, member) }
  end

  # The champs a member's display depends on: the ones its condition can read
  # and its block.
  def dependencies(member) = [*member.condition.sources.filter { readable?(it, member) }, *@block_ids[member.stable_id]]

  # Connected components of the graph linking each conditional champ to the
  # champs its condition targets, and a champ of a block to its block when
  # its component reaches outside the block.
  def components
    parent = {}
    find = -> (id) { parent[id] == id || parent[id].nil? ? (parent[id] ||= id) : (parent[id] = find.(parent[id])) }
    union = -> (a, b) { parent[find.(a)] = find.(b) }

    # a champ reading only champs it cannot read is in a cluster of its own,
    # never displayed
    @conditional_type_de_champs.each do |tdc|
      find.(tdc.stable_id) if tdc.condition.sources.any?
      tdc.condition.sources.each { union.(tdc.stable_id, it) if readable?(it, tdc) }
    end

    outside = parent.keys.filter { @by_stable_id.key?(it) && !@block_ids.key?(it) }.map { find.(it) }.to_set
    joining = @conditional_type_de_champs.filter { @block_ids.key?(it.stable_id) && parent.key?(it.stable_id) && outside.include?(find.(it.stable_id)) }
    joining.each { union.(it.stable_id, @block_ids[it.stable_id]) }

    parent.keys.group_by { find.(it) }.values.map { |ids| ids.filter_map { @by_stable_id[it] } }
  end

  def cluster(type_de_champs)
    members = ordered(type_de_champs.filter(&:condition?))
    sources = sources(members)
    block = row_block(type_de_champs)

    Cluster.new(sources:, members:, branches: branches(sources, members, block), block:)
  end

  def row_block(type_de_champs)
    block_ids = type_de_champs.map { @block_ids[it.stable_id] }.uniq
    @by_stable_id[block_ids.first] if block_ids.size == 1 && !block_ids.first.nil?
  end

  # In form order, the columns of a champ in the order the comparisons read them.
  def sources(members)
    terms = members.flat_map { comparisons_of(it) }.map(&:left).uniq

    @type_de_champs.flat_map do |type_de_champ|
      terms.filter { it.stable_id == type_de_champ.stable_id }.map { Source.new(type_de_champ:, term: it) }
    end
  end

  # Regions are bounded before being built: a multiple choice has one per
  # subset of its mentioned options.
  def branches(sources, members, block)
    return if sources.map { max_regions_of(it, members) }.reduce(1, :*) > MAX_BRANCHES

    enumerate(sources.to_h { [it.term, regions_of(it, members)] }, members, block)
  end

  def max_regions_of(source, members)
    values, comparisons = values_and_comparisons(source, members)

    count = values ? values.max_regions(comparisons.map { operator_and_value(it) }) : 0

    source.blankable? ? count + 1 : [count, 1].max
  end

  # A region is cut so that a comparison holds on all of it or on none of it:
  # which comparisons hold is settled once per region, and looked up per branch.
  def regions_of(source, members)
    values, comparisons = values_and_comparisons(source, members)

    regions = values ? values.regions(comparisons.map { operator_and_value(it) }) : []
    regions << Logic::PossibleValues::Blank if regions.empty? || source.blankable?

    regions.each do |region|
      @holding[source.term][region] = comparisons.filter { !region.restrict(*operator_and_value(it)).empty? }.to_set
    end

    regions
  end

  # The values of the source (nil when no condition can reason about it) and
  # the comparisons the members put on it, computed once per source.
  def values_and_comparisons(source, members)
    @values_and_comparisons ||= {}
    @values_and_comparisons[source.term] ||= [
      possible_values(source),
      members.flat_map { comparisons_of(it) }.filter { it.left == source.term }.uniq,
    ]
  end

  def possible_values(source)
    values = source.term.possible_values(@type_de_champs)

    source.checked? ? values&.restrict(Logic::Eq, true) : values
  end

  def operator_and_value(comparison) = [comparison.class, comparison.right.value]

  def enumerate(regions, members, block)
    terms = regions.keys
    choices = terms.empty? ? [[]] : regions.values.first.product(*regions.values.drop(1))

    choices.map do |choice|
      assignment = terms.zip(choice).to_h
      Branch.new(regions: assignment, visible: visible_in(assignment, members, block))
    end
  end

  # Members with the conditional champs they target before them, so that a
  # source is decided before its dependents whatever the form order (a draft
  # may have a source moved below them); members targeting each other keep
  # the form order.
  def ordered(members)
    remaining = members.dup
    ordered = []

    while remaining.any?
      pending = remaining.map(&:stable_id)
      ready = remaining.filter { |member| (dependencies(member) & pending).empty? }.presence || [remaining.first]

      ordered.concat(ready)
      remaining -= ready
    end

    ordered
  end

  # A source is displayed when unconditional or already found visible.
  def visible_in(assignment, members, block)
    members.each_with_object(Set.new) do |member, visible|
      visible << member.stable_id if in_displayed_block?(member, block, visible) && holds?(member.condition, member, assignment, visible)
    end
  end

  # Within the rows of the cluster's block, the block is taken as displayed.
  def in_displayed_block?(member, block, visible)
    block_id = @block_ids[member.stable_id]

    block_id.nil? || block_id == block&.stable_id || displayed?(block_id, visible)
  end

  def holds?(term, member, assignment, visible)
    case term
    when Logic::And then term.operands.all? { holds?(it, member, assignment, visible) }
    when Logic::Or then term.operands.any? { holds?(it, member, assignment, visible) }
    when Logic::EmptyOperator then true
    else
      term.checkable? && readable?(term.left.stable_id, member) && displayed?(term.left.stable_id, visible) && holds_in?(term, assignment.fetch(term.left))
    end
  end

  def displayed?(stable_id, visible)
    @by_stable_id.key?(stable_id) && (!@conditional.include?(stable_id) || visible.include?(stable_id))
  end

  def holds_in?(comparison, region) = @holding.fetch(comparison.left).fetch(region).include?(comparison)
end
