# frozen_string_literal: true

class TypeDeChamp < ApplicationRecord
  # STI on the historical type_champ column: values are enum strings ('text'),
  # not class names, so find_sti_class/sti_name below translate both ways.
  self.inheritance_column = :type_champ
  class_attribute :boolean_option_keys, default: [].freeze

  include EstimatedDurationConcern

  STRUCTURE = :structure
  STANDARD = :standard
  CHOICE = :choice
  IDENTIFICATION = :identification
  LOCALISATION = :localisation
  FRANCE_CONNECT = :france_connect
  REFERENTIEL = :referentiel

  # Categories and types in the order the editor menu lists them (UX
  # decision of 2026-03-19 on #12781). Every type must appear here.
  CATEGORIES = [STRUCTURE, STANDARD, CHOICE, IDENTIFICATION, LOCALISATION, FRANCE_CONNECT, REFERENTIEL]
  MENU_ORDER = [
    'header_section', 'explication',
    'text', 'textarea', 'integer_number', 'decimal_number', 'formatted', 'date', 'datetime', 'piece_justificative', 'repetition', 'dossier_link',
    'drop_down_list', 'multiple_drop_down_list', 'linked_drop_down_list', 'yes_no', 'checkbox',
    'civilite', 'email', 'phone', 'siret', 'rna', 'rnf', 'annuaire_education', 'iban',
    'address', 'communes', 'departements', 'regions', 'pays', 'epci', 'carte',
    'quotient_familial', 'etudiant_boursier', 'aah', 'aeeh', 'ars',
    'referentiel', 'pre_rempli', 'engagement_juridique',
  ].freeze

  NUMERIC_MENU_VALUE = 'numeric'
  TEMPORAL_MENU_VALUE = 'temporal'

  def self.numeric_type_champ?(type_champ)
    type_champs.value?(type_champ) && find_sti_class(type_champ).menu_value == NUMERIC_MENU_VALUE
  end

  def self.temporal_type_champ?(type_champ)
    type_champs.value?(type_champ) && find_sti_class(type_champ).menu_value == TEMPORAL_MENU_VALUE
  end

  def self.category = STANDARD
  # DSFR icon class shown next to the type in the editor menu
  def self.icon = nil
  def self.menu_position = [CATEGORIES.index(category), MENU_ORDER.index(sti_name) || MENU_ORDER.size]
  def self.menu_value = sti_name
  def self.feature_flag = nil
  def self.private_only? = false
  def self.public_only? = false
  def self.allowed_in_repetition? = true
  def self.simple_routable? = false
  def self.conditionable? = false

  enum :type_champ, {
    engagement_juridique: 'engagement_juridique',
    header_section: 'header_section',
    repetition: 'repetition',
    dossier_link: 'dossier_link',
    explication: 'explication',
    civilite: 'civilite',
    email: 'email',
    phone: 'phone',
    address: 'address',
    communes: 'communes',
    departements: 'departements',
    regions: 'regions',
    pays: 'pays',
    iban: 'iban',
    siret: 'siret',
    text: 'text',
    textarea: 'textarea',
    decimal_number: 'decimal_number',
    integer_number: 'integer_number',
    formatted: 'formatted',
    date: 'date',
    datetime: 'datetime',
    piece_justificative: 'piece_justificative',
    checkbox: 'checkbox',
    drop_down_list: 'drop_down_list',
    multiple_drop_down_list: 'multiple_drop_down_list',
    linked_drop_down_list: 'linked_drop_down_list',
    yes_no: 'yes_no',
    annuaire_education: 'annuaire_education',
    rna: 'rna',
    rnf: 'rnf',
    carte: 'carte',
    epci: 'epci',
    referentiel: 'referentiel',
    pre_rempli: 'pre_rempli',
    quotient_familial: 'quotient_familial',
    etudiant_boursier: 'etudiant_boursier',
    aah: 'aah',
    aeeh: 'aeeh',
    ars: 'ars',
  }

  belongs_to :referentiel, optional: true, inverse_of: :type_de_champs
  belongs_to :procedure, -> { with_discarded }, inverse_of: :type_de_champs

  attribute :options, IndifferentJsonbType.new

  serialize :condition, coder: LogicSerializer

  scope :public_only, -> { where(private: false) }
  scope :private_only, -> { where(private: true) }
  scope :repetition, -> { where(type_champ: type_champs.fetch(:repetition)) }
  scope :not_repetition, -> { where.not(type_champ: type_champs.fetch(:repetition)) }
  scope :not_condition, -> { where(condition: nil) }
  scope :fillable, -> { where.not(type_champ: [type_champs.fetch(:header_section), type_champs.fetch(:explication)]) }
  scope :with_header_section, -> { where.not(type_champ: TypeDeChamp.type_champs[:explication]) }
  scope :mandatory, -> { where(mandatory: true) }

  scope :dubious, -> {
    where("unaccent(types_de_champ.libelle) ~* unaccent(?)", DubiousProcedure.forbidden_regexp)
      .where(type_champ: [TypeDeChamp.type_champs.fetch(:text), TypeDeChamp.type_champs.fetch(:textarea)])
  }

  has_one_attached :piece_justificative_template
  has_one_attached :notice_explicative

  validates :type_champ, presence: true, allow_blank: false, allow_nil: false

  after_create :populate_stable_id

  before_validation :enforce_mandatory_constraints
  before_validation :set_default_libelle, if: -> { type_champ_changed? }

  normalizes :libelle, with: -> (value) { value.strip }

  before_save :remove_attachment, if: -> { type_champ_changed? }
  before_save :clean_referentiel

  def libelle_with_parent
    if (repetition = enclosing_repetition)
      "#{repetition.libelle} - #{libelle}"
    else
      libelle
    end
  end

  def libelle_optionnal? = false
  def display_libelle = libelle
  def libelle_configurable? = true
  def description_configurable? = true
  def has_label? = true
  def customizable? = false

  def params_for_champ
    {
      type_de_champ: self,
      private: private?,
      type: champ_class.name,
      stable_id:,
      stream: Dossier::MAIN_STREAM,
    }
  end

  def champ_class
    self.class.type_champ_to_champ_class_name(type_champ).constantize
  end

  def build_champ(params = {})
    champ_class.new(params_for_champ.merge(params))
  end

  # Changing type_champ cannot change the class of an already-instantiated
  # record: save the change through an instance of the target subclass, so its
  # validations and callbacks apply instead of the source type's.
  def becomes_type(new_type_champ)
    becomes(self.class.find_sti_class(new_type_champ))
  end

  # the revisions of its procedure laying it out
  def revisions
    ProcedureRevision.where(procedure_id:).laying_out(self)
  end

  def only_present_on_draft?
    # two are enough to tell
    laid_out_by = revisions.take(2)
    laid_out_by.one? && laid_out_by.first.draft?
  end

  def prefillable? = false

  def fillable? = true

  def must_be_mandatory? = false

  def cannot_be_mandatory? = false

  def hidden_from_usager? = false

  def public?
    !private?
  end

  def france_connect? = false

  def api_particulier? = false

  def any_drop_down_list? = false

  def options_for_select = nil

  def previous_section_level(upper_tdcs)
    previous_header_section = upper_tdcs.reverse.find(&:header_section?)

    return 0 if !previous_header_section
    previous_header_section.header_section_level_value.to_i
  end

  def to_typed_id
    GraphQL::Schema::UniqueWithinType.encode('Champ', stable_id)
  end

  def read_attribute_for_serialization(name)
    if name == 'id'
      stable_id
    else
      super
    end
  end

  # dom ids follow the stable_id so they survive the revision clones
  def to_key = ([stable_id] if stable_id)

  # We should refresh all champs after update except for champs using react or
  # custom refresh logic (RNA, SIRET, etc.)
  def refresh_after_update? = true

  def min_repetitions? = false

  def simple_routable? = self.class.simple_routable?

  def conditionable? = self.class.conditionable?

  def condition_value_type = :unmanaged
  def condition_options = []

  def public_id(row_id)
    self.class.public_id(stable_id, row_id)
  end

  def self.option_keys = []
  def self.column_type = :text

  # Attributes the revision diff compares between two versions of this type de
  # champ (see RevisionComparisonConcern). Keys become
  # ProcedureRevisionChange::UpdateChamp#attribute, values are compared with
  # == and reported as-is, unless wrapped in a RevisionDiffValue. The keys of
  # the new version drive the comparison, so a subclass omits a key when it
  # does not apply to the current state of the type de champ.
  def revision_diff_attributes(revision)
    {
      libelle:,
      description:,
      mandatory: mandatory?,
      condition: RevisionDiffValue.new(condition) { condition&.to_s(revision.type_de_champs) },
    }.merge(revision_diff_options)
  end

  # Defaults to the declared editable options, boolean options being read
  # through their predicate so that "1", true and nil compare and report
  # alike. Override when an option needs a different comparison or report
  # value, or is not meaningful to diff.
  def revision_diff_options
    self.class.option_keys.index_with { self.class.boolean_option_keys.include?(it) ? public_send(:"#{it}?") : public_send(it) }
  end

  def clean_options
    options.slice(*self.class.option_keys.map(&:to_s))
  end

  def allowed_content_types = AUTHORIZED_CONTENT_TYPES

  def champ_value(champ)
    if champ_blank?(champ)
      champ_default_value
    else
      typed_champ_value(champ)
    end
  end

  def champ_value_for_api(champ, version: 2)
    if champ_blank?(champ)
      champ_default_api_value(version)
    else
      typed_champ_value_for_api(champ, version:)
    end
  end

  def champ_value_for_export(champ, path = :value)
    if champ_blank?(champ)
      champ_default_export_value(path)
    else
      typed_champ_value_for_export(champ, path)
    end
  end

  def champ_value_for_tag(champ, path = :value)
    if champ_blank?(champ)
      ''
    else
      typed_champ_value_for_tag(champ, path)
    end
  end

  def champ_blank?(champ)
    # no champ
    return true if champ.nil?
    # type de champ on the revision changed
    if champ.is_type?(type_champ) || castable_on_change?(champ.last_write_type_champ, type_champ)
      typed_champ_blank?(champ)
    else
      true
    end
  end

  def mandatory_blank?(champ)
    # no champ
    return true if champ.nil?
    # type de champ on the revision changed
    if champ.is_type?(type_champ) || castable_on_change?(champ.last_write_type_champ, type_champ)
      mandatory? && typed_champ_blank_or_invalid?(champ)
    else
      true
    end
  end

  def typed_champ_value(champ)
    champ.value.present? ? champ_text_value(champ) : champ_default_value
  end

  def typed_champ_value_for_api(champ, version: 2)
    case version
    when 2
      typed_champ_value(champ)
    else
      champ.value.presence || champ_default_api_value(version)
    end
  end

  def typed_champ_value_for_export(champ, path = :value)
    path == :value ? champ_text_value(champ).presence : champ_default_export_value(path)
  end

  def typed_champ_value_for_tag(champ, path = :value)
    path == :value ? typed_champ_value(champ) : nil
  end

  def champ_default_value
    ''
  end

  def champ_default_export_value(path = :value)
    nil
  end

  def champ_default_api_value(version = 2)
    case version
    when 2
      ''
    else
      nil
    end
  end

  def typed_champ_blank?(champ) = champ.value.blank?
  def typed_champ_blank_or_invalid?(champ) = typed_champ_blank?(champ)

  def tags_for_template
    type_de_champ = self
    conditional = type_de_champ.condition.present?
    paths.map do |path|
      path.merge(
        libelle: TagsSubstitutionConcern::TagsParser.normalize(path[:libelle]),
        id: path[:path] == :value ? "tdc#{stable_id}" : "tdc#{stable_id}/#{path[:path]}",
        conditional:,
        mandatory: mandatory?,
        lambda: -> (dossier) { dossier.champ_value_for_tag(type_de_champ, path[:path]) }
      )
    end
  end

  def libelles_for_export
    paths.map { [_1[:libelle], _1[:path]] }
  end

  def canonical_column(procedure_id:, displayable: true, prefix: nil)
    return nil unless fillable?

    Columns::ChampColumn.new(
      procedure_id:,
      stable_id:,
      tdc_type: type_champ,
      label: libelle_with_prefix(prefix),
      type: self.class.column_type,
      displayable:,
      options_for_select:,
      mandatory: mandatory?
    )
  end

  # The column used to describe a change of this champ to the usager and in
  # the API (see ChangedColumn).
  def change_column(procedure_id:, prefix: nil)
    canonical_column(procedure_id:, prefix:)
  end

  def columns(procedure_id:, displayable: true, prefix: nil)
    [canonical_column(procedure_id:, displayable:, prefix:)].compact
  end

  def customization_column(procedure_id:)
    columns(procedure_id:).find(&:displayable)
  end

  def info_columns(procedure:)
    # Extract labels from columns, removing the libelle prefix automatically
    # Example: "Commune - code postal" => "code postal"
    regex_prefix = /^#{Regexp.escape(libelle)}[^\p{L}]+/

    columns(procedure_id: procedure.id).filter_map do |column|
      column.label.sub(regex_prefix, '')
    end
  end

  def html_id(row_id = nil)
    self.class.html_id(public_id(row_id))
  end

  class << self
    def public_id(stable_id, row_id)
      if row_id.blank?
        stable_id.to_s
      else
        "#{stable_id}-#{row_id}"
      end
    end

    # Usable without a type de champ instance, for a champ that is no longer in the
    # revision and can only be identified by the public_id the browser posted.
    def html_id(public_id)
      "champ-#{public_id}"
    end

    def type_champ_to_champ_class_name(type_champ)
      "Champs::#{type_champ.classify}Champ"
    end

    def type_champ_to_class_name(type_champ)
      "TypesDeChamp::#{type_champ.classify}TypeDeChamp"
    end

    def find_sti_class(type_name) = type_champ_to_class_name(type_name.to_s).constantize

    def type_champ_classes = type_champs.values.map { find_sti_class(_1) }

    def conditionable_types = type_champ_classes.filter(&:conditionable?)

    def simple_routable_types = conditionable_types.filter(&:simple_routable?)

    def custom_routable_types = conditionable_types.reject(&:simple_routable?)

    def sti_name = CLASS_NAME_TO_TYPE_CHAMP[name]

    # Forms, params, dom ids and i18n keys expect 'type_de_champ' for every subclass.
    def model_name
      self == TypeDeChamp ? super : TypeDeChamp.model_name
    end

    # Predicates over jsonb options read as booleans: the editor form writes
    # "1"/"0", the defaults and the LLM improver write true/false.
    def boolean_options(*keys)
      self.boolean_option_keys += keys
      keys.each do |key|
        define_method(:"#{key}?") { ActiveModel::Type::Boolean.new.cast(public_send(key)) || false }
      end
    end
  end

  CHAMP_TYPE_TO_TYPE_CHAMP = type_champs.values.index_by { type_champ_to_champ_class_name(_1) }
  CLASS_NAME_TO_TYPE_CHAMP = type_champs.values.index_by { type_champ_to_class_name(_1) }

  class NotLaidOutError < StandardError
    def initialize(type_de_champ)
      super("type de champ #{type_de_champ.id} was not laid out: get it from a revision")
    end
  end

  # The template of a piece justificative and the notice of an explication,
  # loaded at once where each type de champ would run its own queries. On the
  # instances given: a revision laid out again holds other ones.
  def self.preload_attachments(type_de_champs)
    { piece_justificative_template_attachment: :piece_justificative?, notice_explicative_attachment: :explication? }.each do |association, predicate|
      ActiveRecord::Associations::Preloader.new(records: type_de_champs.filter(&predicate), associations: { association => :blob }).call
    end
  end

  # block, laid out as the nodes are. A node the block has nothing for is left
  # out, with what it holds.
  def self.laid_out(nodes, ancestors = [], revision: nil, &)
    nodes.each_with_object([]) do |node, laid_out_tdcs|
      type_de_champ = yield node
      next if type_de_champ.nil?

      children = laid_out(node.children, [*ancestors, type_de_champ], revision:, &)
      laid_out_tdcs << type_de_champ.lay_out(ancestors:, position: laid_out_tdcs.size, children:, revision:)
    end.freeze
  end

  # Where a type de champ sits depends on who lays it out. A revision lays out
  # its own instances from its tree (ProcedureRevision#type_de_champ and the
  # lists next to it): any other instance knows nothing of its surroundings,
  # and raises when asked.
  def lay_out(ancestors:, position:, children:, revision: nil)
    @ancestors = ancestors.freeze
    @position = position
    @children = children.freeze
    @revision = revision
    self
  end

  # Called by Ruby on the copy, for dup and deep_clone. The copy is in no tree:
  # it must not keep the place of the original.
  def initialize_dup(*)
    @ancestors = nil
    @position = nil
    @children = nil
    @revision = nil
    super
  end

  # The revision that laid it out. The procedure lays out the aggregate of its
  # revisions, which none of them owns: what depends on a revision raises there.
  def revision
    @revision || raise(NotLaidOutError, self)
  end

  # the header sections and the repetition holding it, outermost first
  def ancestors
    @ancestors || raise(NotLaidOutError, self)
  end

  # its index in the children of its parent, or at the top of the tree
  def position
    @position || raise(NotLaidOutError, self)
  end

  # what a header section or a repetition directly holds
  def children
    @children || raise(NotLaidOutError, self)
  end

  # everything it holds in document order, whatever the depth
  def flat_children
    children.flat_map { [it, *it.flat_children] }
  end

  # the ones listed with it, itself included: what its repetition holds, or
  # what sits outside any repetition on its side of the form
  def flat_siblings
    enclosing_repetition&.flat_children || (private? ? revision.private_root_type_de_champs : revision.public_root_type_de_champs)
  end

  def parent
    ancestors.last
  end

  # the ones its parent holds, itself included, or the top of its side of the form
  def siblings
    parent&.children || (private? ? revision.private_type_de_champs : revision.public_type_de_champs)
  end

  # The header sections right before this one, holding nothing and each under
  # a condition, in document order: titles that stand in for its own above what
  # it holds, one showing at a time ("déclare :" for an association, "le
  # représentant légal déclare :" otherwise). What it holds shows when one of
  # them does, as it did when a condition hid the title only.
  def alternate_headings
    return [] if !header_section? || children.empty?

    siblings.take(position).reverse.take_while { conditioned_empty_header_section?(it) }.reverse
  end

  # the header section this one stands in for (alternate_headings)
  def alternate_heading_for
    return if !conditioned_empty_header_section?(self)

    holder = siblings.drop(position + 1).find { !conditioned_empty_header_section?(it) }
    holder if holder&.header_section? && holder.children.any?
  end

  def in_repetition?
    ancestors.any?(&:repetition?)
  end

  def in_section?
    ancestors.any?(&:header_section?)
  end

  def enclosing_repetition
    ancestors.reverse_each.find(&:repetition?)
  end

  def enclosing_section
    ancestors.reverse_each.find(&:header_section?)
  end

  # How deep in the header sections it sits, from 0 outside any section, a
  # header section counting itself: an h1 at the root is at level 1, and so is
  # what it holds. The header sections of a repetition sit under the ones
  # holding it: the heading outline of the whole form, up to 6.
  def level
    ancestors.count(&:header_section?) + (header_section? ? 1 : 0)
  end

  # Whether the form numbers the header sections listed with it: never in a
  # repetition, nor once one of them starts with a number of its own.
  def section_numbered?
    !in_repetition? && flat_siblings.none? { it.header_section? && it.libelle&.match?(/^\d/) }
  end

  # the libelle of a header section as the form shows it, after its number
  def numbered_libelle
    section_numbered? ? "#{section_number}. #{libelle}" : libelle
  end

  # The number of a header section in the outline of its block, "2.1" for the
  # first one the second section holds: each section holding it, then itself,
  # counted among the header sections of its siblings. The block given tells
  # which ones count (the visible ones of a dossier); one that does not still
  # holds its own.
  def section_number
    sections = [*ancestors.reverse_each.take_while(&:header_section?).reverse, self]

    sections.map do |section|
      count = section.siblings.take(section.position + 1).count { it.header_section? && (!block_given? || yield(it)) }
      # under a first section that does not count
      [count, 1].max
    end.join('.')
  end

  def used_by_routing_rules?
    revision.procedure.used_by_routing_rules?(self)
  end

  def used_by_referentiel_urls?
    revision.procedure.used_by_referentiel_urls?(self)
  end

  def used_by_ineligibilite_rules?
    revision.ineligibilite_enabled? && stable_id.in?(revision.ineligibilite_rules&.sources || [])
  end

  def type_champ_lock_reason
    if used_by_routing_rules?
      :used_by_routing_rules
    elsif used_by_referentiel_urls?
      :used_by_referentiel_urls
    elsif used_by_ineligibilite_rules?
      :used_by_ineligibilite_rules
    end
  end

  def type_champ_locked?
    type_champ_lock_reason.present?
  end

  # What keeps its type as it is: the lock, or the champs a repetition holds,
  # which would leave the draft with it for good. The latter is not shown as a
  # lock: it comes and goes as the editor adds and removes them.
  def type_change_lock_reason
    type_champ_lock_reason || (:repetition_holding_champs if repetition? && children.any?)
  end

  def type_change_locked?
    type_change_lock_reason.present?
  end

  def type_change_locked_message
    case type_change_lock_reason
    when :used_by_routing_rules
      I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_routing_rules", type_de_champ: libelle)
    when :used_by_referentiel_urls
      I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_referentiel_urls", type_de_champ: libelle)
    when :used_by_ineligibilite_rules
      I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_ineligibilite_rules", type_de_champ: libelle)
    when :repetition_holding_champs
      I18n.t("activerecord.errors.type_de_champ.locked.update.repetition_holding_champs", type_de_champ: libelle)
    end
  end

  def deletion_locked_message
    case type_champ_lock_reason
    when :used_by_routing_rules
      I18n.t("activerecord.errors.type_de_champ.locked.destroy.used_by_routing_rules", type_de_champ: libelle)
    when :used_by_referentiel_urls
      I18n.t("activerecord.errors.type_de_champ.locked.destroy.used_by_referentiel_urls", type_de_champ: libelle)
    when :used_by_ineligibilite_rules
      I18n.t("activerecord.errors.type_de_champ.locked.destroy.used_by_ineligibilite_rules", type_de_champ: libelle)
    end
  end

  def referentiel_type_de_champ_using_url
    revision.type_de_champs
      .filter(&:referentiel?)
      .find { it.referentiel.is_a?(Referentiels::APIReferentiel) && stable_id.in?(it.referentiel.tiptap_mention_stable_ids) }
  end

  def prefilled_by_type_de_champ
    revision.type_de_champs
      .filter(&:referentiel?)
      .find { stable_id.to_s.in?(it.referentiel_mapping_prefillable_stable_ids.map(&:to_s)) }
  end

  # Dans son propre bloc, seuls les types de champ qui suivent ; dans l'autre, tous :
  # l'ordre entre le formulaire et les annotations n'a pas de sens.
  def prefill_targets
    public_type_de_champs, private_type_de_champs = revision.public_flat_type_de_champs, revision.private_flat_type_de_champs

    if private?
      public_type_de_champs + type_de_champs_after_self(private_type_de_champs)
    else
      type_de_champs_after_self(public_type_de_champs) + private_type_de_champs
    end
  end

  # Ceux qui le précèdent dans sa ligne, puis ceux qui précèdent sa répétition ;
  # une annotation voit en plus tout le formulaire hors répétitions.
  def upper_type_de_champs
    upper = preceding_type_de_champs
    upper += enclosing_repetition.upper_type_de_champs if in_repetition?
    upper += revision.public_root_type_de_champs if private? && !in_repetition?
    upper
  end

  # Ceux qu'une condition portée par celui-ci peut citer.
  def condition_source_type_de_champs
    sources = upper_type_de_champs

    if public? && revision.procedure.feature_enabled?(:annotation_condition_champs_public)
      sources += revision.private_root_type_de_champs
    end

    sources
  end

  def stable_ids_used_in_referentiel_url
    referentiel.is_a?(Referentiels::APIReferentiel) ? referentiel.tiptap_mention_stable_ids : []
  end

  private

  def preceding_type_de_champs
    flat_siblings.take_while { it.stable_id != stable_id }
  end

  def conditioned_empty_header_section?(type_de_champ)
    type_de_champ.header_section? && type_de_champ.children.empty? && type_de_champ.condition.present?
  end

  # within a repetition, the ones of its row only. By stable id: a later edit
  # lays the revision out anew, without this instance.
  def type_de_champs_after_self(type_de_champs)
    (enclosing_repetition&.flat_children || type_de_champs).drop_while { it.stable_id != stable_id }.drop(1)
  end

  def set_default_libelle
    old_default, new_default = [type_champ_was, type_champ].map do |type_champ|
      next if type_champ.blank?

      I18n.t(type_champ,
        scope: [:activerecord, :attributes, :type_de_champ, :default_libelle],
        default: I18n.t(type_champ, scope: [:activerecord, :attributes, :type_de_champ, :type_champs]), app_name: APPLICATION_NAME)
    end

    self.libelle = new_default if libelle.blank? || libelle == old_default
  end

  def enforce_mandatory_constraints
    return if mandatory_changed?

    self.mandatory = false if !fillable? || cannot_be_mandatory?
    self.mandatory = true if must_be_mandatory?
  end

  # A value written by a multiple drop-down list, read after a type change.
  def champ_text_value(champ)
    if champ.is_type?(TypeDeChamp.type_champs.fetch(:multiple_drop_down_list))
      TypesDeChamp::MultipleDropDownListTypeDeChamp.parse_selected_options(champ).join(', ')
    else
      champ.value
    end
  end

  def libelle_with_prefix(prefix)
    [prefix, libelle].compact.join(' – ')
  end

  def paths
    [
      {
        libelle:,
        path: :value,
        description:,
      },
    ]
  end

  def castable_on_change?(from_type, to_type)
    Columns::ChampColumn::CAST.key?([from_type.to_sym, to_type.to_sym])
  end

  def populate_stable_id
    if !stable_id
      update_column(:stable_id, id)
    end
  end

  def remove_attachment
    if !piece_justificative? && piece_justificative_template.attached?
      piece_justificative_template.purge_later
    elsif !explication? && notice_explicative.attached?
      notice_explicative.purge_later
    end
  end

  def clean_referentiel
    return if !persisted? || !type_champ_changed? || !referentiel_id?
    self.referentiel_id = nil
  end
end
