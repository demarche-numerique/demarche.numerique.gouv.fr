# frozen_string_literal: true

class ProcedureRevision < ApplicationRecord
  include Logic
  include RevisionDescribableToLLMConcern
  include RevisionComparisonConcern
  include RevisionEditConcern
  self.implicit_order_column = :created_at
  belongs_to :administrateur, optional: true
  belongs_to :procedure, -> { with_discarded }, inverse_of: :revisions, optional: false
  belongs_to :dossier_submitted_message, inverse_of: :revisions, optional: true, dependent: :destroy
  has_many :llm_rule_suggestions, dependent: :destroy, inverse_of: :procedure_revision
  has_many :dossiers, inverse_of: :revision, foreign_key: :revision_id

  # Lays out the types de champ of several revisions in one query, where each
  # revision would run its own, anew if it already had. An instance goes to one
  # revision only: the others get their own instance of the type de champ
  # several revisions hold, built from the same row. Two instances of one
  # revision are two revisions here, each laid out.
  def self.preload_type_de_champs(revisions)
    trees = revisions.uniq(&:object_id).filter(&:persisted?).map { [it, it.type_de_champ_tree] }
    type_de_champs_by_id = TypeDeChamp.where(id: trees.flat_map { it.last.type_de_champ_ids }.uniq).index_by(&:id)
    handed_ids = Set.new

    trees.each do |revision, tree|
      own_type_de_champs_by_id = type_de_champs_by_id.slice(*tree.type_de_champ_ids).transform_values do |type_de_champ|
        handed_ids.add?(type_de_champ.id) ? type_de_champ : TypeDeChamp.instantiate(type_de_champ.attributes_before_type_cast)
      end

      revision.lay_out_type_de_champs(own_type_de_champs_by_id)
    end
  end

  # The types de champ, laid out from the tree: each one knows its ancestors
  # and its children (see TypeDeChamp#lay_out). These two hold the top of the
  # tree, the content of header sections and repetitions being within them.
  def public_type_de_champs = type_de_champ_layout.public_type_de_champs
  def private_type_de_champs = type_de_champ_layout.private_type_de_champs
  def type_de_champ(stable_id) = type_de_champ_layout.type_de_champ(stable_id)

  # Lays out the types de champ again, from the tree as it is now. The ones
  # given are not loaded again, and become the revision's own: an instance
  # handed here must not be given to any other revision, where it sits
  # elsewhere.
  def lay_out_type_de_champs(own_type_de_champs_by_id = {})
    raise ArgumentError, "a revision lays out its types de champ once saved: they have no stable id before" if new_record?

    tree = type_de_champ_tree
    # the layout first: were it to fail, the tree would say it is there
    @type_de_champ_layout = TypeDeChampLayout.lay_out(tree, own_type_de_champs_by_id, revision: self)
    @laid_out_type_de_champ_tree = tree

    self
  end

  def type_de_champs_laid_out? = @laid_out_type_de_champ_tree.equal?(type_de_champ_tree)

  def type_de_champs = type_de_champ_layout.type_de_champs
  def public_flat_type_de_champs = type_de_champ_layout.public_flat_type_de_champs
  def private_flat_type_de_champs = type_de_champ_layout.private_flat_type_de_champs
  # root as in not within a repetition: header sections and their content are all there
  def public_root_type_de_champs = type_de_champ_layout.public_root_type_de_champs
  def private_root_type_de_champs = type_de_champ_layout.private_root_type_de_champs
  def root_type_de_champs = type_de_champ_layout.root_type_de_champs

  has_one :draft_procedure, -> { with_discarded }, class_name: 'Procedure', foreign_key: :draft_revision_id, dependent: :nullify, inverse_of: :draft_revision
  has_one :published_procedure, -> { with_discarded }, class_name: 'Procedure', foreign_key: :published_revision_id, dependent: :nullify, inverse_of: :published_revision

  scope :ordered, -> { order(:created_at) }
  # the database searches the trees: those of a procedure weigh up to a few megabytes
  scope :laying_out, -> (type_de_champ) { where("jsonb_path_exists(type_de_champ_tree, 'strict $.** ? (@.type_de_champ_id == $id)', CAST(:vars AS jsonb))", vars: { id: type_de_champ.id }.to_json) }

  validates :ineligibilite_message, presence: true, if: -> { ineligibilite_enabled? }

  delegate :path, to: :procedure, prefix: true

  validate :ineligibilite_rules_are_valid?,
    on: [:ineligibilite_rules_editor, :publication]
  validates :ineligibilite_message,
    presence: true,
    if: -> { ineligibilite_enabled? },
    on: [:ineligibilite_rules_editor, :publication]
  validates :ineligibilite_rules,
    presence: true,
    if: -> { ineligibilite_enabled? },
    on: [:ineligibilite_rules_editor, :publication]

  serialize :ineligibilite_rules, coder: LogicSerializer

  # Stored with every edit of a draft, and once and for all on publication.
  # Empty at creation, the column default: never null.
  attribute :type_de_champ_tree, :type_de_champ_tree

  def draft?
    procedure.draft_revision_id == id
  end

  def locked?
    !draft?
  end

  def dossier_for_preview(user)
    dossier = Dossier
      .create_with(autorisation_donnees: true)
      .find_or_initialize_by(revision: self, user: user, for_procedure_preview: true, state: Dossier.states.fetch(:brouillon))

    if dossier.new_record?
      dossier.build_default_values
      dossier.save!
    end

    dossier
  end

  # Every Logic tree this champ's value feeds, beyond the visibility of another
  # question: the eligibility rules and the routing rules read it too, and a
  # repetition child can condition on it — which dependent_conditions, limited
  # to the root type de champs, does not reach. None of the three is recomputed
  # once the dossier is submitted.
  def used_by_a_condition?(tdc)
    stable_id = tdc.stable_id

    # Une question du formulaire peut être conditionnée par une annotation : la dépendance va
    # dans les deux sens, il faut scanner les deux collections.
    return true if type_de_champs.any? { it.condition? && it.condition.sources.include?(stable_id) }
    return true if ineligibilite_enabled? && ineligibilite_rules&.sources&.include?(stable_id)

    procedure.used_by_routing_rules?(tdc)
  end

  def dependent_conditions(tdc)
    stable_id = tdc.stable_id

    tdcs = tdc.public? ? public_root_type_de_champs + private_root_type_de_champs : private_root_type_de_champs
    tdcs.filter do |other_tdc|
      next if !other_tdc.condition?

      other_tdc.condition.sources.include?(stable_id)
    end
  end

  # Estimated duration to fill the form, in seconds, from the shortest way
  # through the conditions to the longest.
  #
  # A locked revision can no longer change, so it is cached on its own key
  # alone, without loading its champs; a draft is also keyed on its champs
  # (their number and latest change), so that it is recomputed once per edit
  # rather than on every render.
  def estimated_fill_duration_range
    Rails.cache.fetch([self, *draft_champs_version, 'estimated_fill_duration_range'], expires_in: 12.hours) do
      compute_estimated_fill_duration_range
    end
  end

  # The ways the conditions unfold the public form, one tree per cluster of
  # champs linked by the champs they target.
  def branch_trees
    Logic::Branches.new(public_root_type_de_champs.to_a).clusters.map { Logic::BranchTree.new(it) }
  end

  def conditional? = public_root_type_de_champs.any?(&:condition?)

  def estimated_fill_duration_minutes
    range = estimated_fill_duration_range

    minutes(range.begin)..minutes(range.end)
  end

  # Estimated duration to fill the given champs, in minutes
  def estimated_minutes(type_de_champs) = minutes(type_de_champs.sum { estimated_champ_duration(it) })

  def carte?
    public_root_type_de_champs.any?(&:carte?)
  end

  def has_france_connect_type_de_champ?
    public_root_type_de_champs.any?(&:france_connect?)
  end

  def simple_routable_type_de_champs
    public_root_type_de_champs.filter(&:simple_routable?)
  end

  def conditionable_type_de_champs
    public_flat_type_de_champs.filter(&:conditionable?)
  end

  def champ_value_in_condition?
    conditions = type_de_champs.filter_map(&:condition) + [ineligibilite_rules].compact

    conditions
      .flat_map(&:terms)
      .any? { _1.is_a?(Logic::ChampValue) }
  end

  private

  # The instances laid out are the revision's own, loaded for it: another
  # revision lays out the same types de champ elsewhere.
  #
  # They are laid out from the stored tree, and again once it is another
  # object: an edit writes it, a reload reads it again.
  def type_de_champ_layout
    lay_out_type_de_champs if !type_de_champs_laid_out?

    @type_de_champ_layout
  end

  def minutes(seconds) = [1, (seconds / 60.0).round].max

  def draft_champs_version
    return [] if locked?

    tdcs = public_flat_type_de_champs

    [tdcs.size, tdcs.map(&:updated_at).max&.utc&.to_fs(:usec)]
  end

  # Estimated duration to fill one champ, in seconds: reading, then filling
  # when the champ is fillable, halved when it is optional.
  def estimated_champ_duration(tdc)
    return tdc.estimated_read_duration unless tdc.fillable?

    duration = tdc.estimated_read_duration + tdc.estimated_fill_duration
    duration /= 2 unless tdc.mandatory?

    duration
  end

  # Champs displayed whatever the filling count once; the others count for
  # the shortest and longest branch of their cluster (see Logic::Branches),
  # or for nothing and everything when the cluster is too big to enumerate.
  #
  # A repeatable block counts as a range, the clusters within its rows adding
  # their shortest and longest branch to it; its champs reading the rest of
  # the form count in the clusters there. Such a cluster may grow too big to
  # enumerate: the estimate leaving the conditions within blocks out still
  # bounds the longest way.
  def compute_estimated_fill_duration_range
    range, capped = fill_duration_range(public_flat_type_de_champs.to_a)
    return range unless capped

    range.begin..[range.end, fill_duration_range(public_root_type_de_champs.to_a).first.end].min
  end

  # [range, whether a cluster joined by champs of a block is too big to enumerate]
  def fill_duration_range(type_de_champs)
    row_clusters, clusters = Logic::Branches.new(type_de_champs).clusters.partition(&:block)
    conditional = (clusters + row_clusters).flat_map(&:members).map(&:stable_id).to_set
    durations = estimated_durations(conditional, row_clusters)

    always = public_root_type_de_champs.reject { conditional.include?(it.stable_id) }.map { durations.fetch(it.stable_id) }
    range = sum_ranges(always + clusters.map { branch_bounds(it, durations) })

    [range, clusters.any? { |cluster| cluster.capped? && cluster.members.any?(&:in_repetition?) }]
  end

  # The shortest and longest branch of a cluster, its members counting the
  # low end of their duration in the one, the high end in the other.
  def branch_bounds(cluster, durations)
    member_durations = cluster.members.map { [it.stable_id, durations.fetch(it.stable_id)] }
    return 0..member_durations.sum { it.last.end } if cluster.capped?

    # in seconds: summing durations over thousands of branches would cost more
    # than unfolding them
    low = member_durations.to_h { |stable_id, duration| [stable_id, duration.begin.to_f] }
    high = member_durations.to_h { |stable_id, duration| [stable_id, duration.end.to_f] }

    shortest = cluster.branches.map { |branch| branch.visible.sum { low.fetch(it) } }.min
    longest = cluster.branches.map { |branch| branch.visible.sum { high.fetch(it) } }.max

    shortest.seconds..longest.seconds
  end

  # The duration of every public champ by stable id, as a range
  def estimated_durations(conditional, row_clusters)
    rows = row_clusters.group_by { it.block.stable_id }

    public_root_type_de_champs.each_with_object({}) do |tdc, durations|
      if tdc.repetition?
        durations.merge!(estimated_block_durations(tdc, conditional, rows.fetch(tdc.stable_id, [])))
      else
        duration = estimated_champ_duration(tdc)
        durations[tdc.stable_id] = duration..duration
      end
    end
  end

  # A block counts its reading, its champs displayed in every row and the
  # clusters within its rows; its other champs count their rows in the
  # clusters they join. An optional block is halved as a whole.
  def estimated_block_durations(block, conditional, row_clusters)
    weights = block.flat_children.to_h do |child|
      duration = block.estimated_child_duration(child)
      [child.stable_id, duration..duration]
    end

    always = block.estimated_read_duration + weights.sum { |stable_id, weight| conditional.include?(stable_id) ? 0 : weight.end }
    rows = sum_ranges(row_clusters.map { branch_bounds(it, weights) })

    { block.stable_id => (always + rows.begin)..(always + rows.end), **weights }
      .transform_values { block.mandatory? ? it : (it.begin / 2.0)..(it.end / 2.0) }
  end

  def sum_ranges(ranges) = ranges.sum(&:begin)..ranges.sum(&:end)

  def ineligibilite_rules_are_valid?
    return unless ineligibilite_rules

    # The solver only judges rules that are in use: leftover rules of a
    # disabled ineligibility must not block publication
    tdcs = public_flat_type_de_champs
    rules_errors = ineligibilite_enabled? ? Logic.errors(ineligibilite_rules, tdcs) : ineligibilite_rules.errors(tdcs)

    if rules_errors.any? || ineligibilite_rules.type == :empty
      errors.add(:ineligibilite_rules, :invalid)
    end
  end
end
