# frozen_string_literal: true

module ProcedureCloneConcern
  extend ActiveSupport::Concern

  # What to do when an attribute is added to Procedure model ? Follow these steps:
  # A) 3 options are available:
  #   1) To keep the value in the cloned procedure -> nothing to do
  #   2) To nullify or reset the value in the cloned procedure -> make the change in #initialize_clone_defaults
  #   3) To let the admin choose to keep it or not -> add it to clone settings, following the example of commit 1138ab1 (PR #11644)
  # B) Add the attribute to MANAGED_ATTRIBUTES to make the tests pass

  MANAGED_ATTRIBUTES = [
    'id',
    'libelle',
    'description',
    'organisation',
    'created_at',
    'updated_at',
    'euro_flag',
    'lien_site_web',
    'lien_notice',
    'for_individual',
    'auto_archive_on',
    'published_at',
    'hidden_at',
    'whitelisted_at',
    'ask_birthday',
    'web_hook_url',
    'cloned_from_library',
    'parent_procedure_id',
    'aasm_state',
    'service_id',
    'duree_conservation_dossiers_dans_ds',
    'cadre_juridique',
    'juridique_required',
    'declarative_with_state',
    'monavis_embed',
    'closed_at',
    'unpublished_at',
    'canonical_procedure_id',
    'api_entreprise_token',
    'draft_revision_id',
    'published_revision_id',
    'allow_expert_review',
    'experts_require_administrateur_invitation',
    'routing_enabled',
    'instructeurs_self_management_enabled',
    'self_management_restricted_to_email_domain',
    'instructeurs_can_edit_dossiers',
    'zone_id',
    'lien_dpo',
    'replaced_by_procedure_id',
    'opendata',
    'duree_conservation_etendue_par_ds',
    'max_duree_conservation_dossiers_dans_ds',
    'piece_justificative_multiple',
    'estimated_duration_visible',
    'estimated_processing_duration_visible',
    'estimated_dossiers_count',
    'legacy_export_order',
    'section_conditions_enabled',
    'dossiers_count_computed_at',
    'allow_expert_messaging',
    'defaut_groupe_instructeur_id',
    'description_target_audience',
    'description_pj',
    'lien_notice_error',
    'lien_dpo_error',
    'sva_svr',
    'hidden_at_as_template',
    'chorus',
    'template',
    'closing_reason',
    'closing_details',
    'closing_notification_brouillon',
    'closing_notification_en_cours',
    'accuse_lecture',
    'for_tiers_enabled',
    'hide_instructeurs_email',
    'rdv_enabled',
    'routing_alert',
    'api_particulier_token',
    'no_gender',
    'pro_connect_restriction',
    'pro_connect_for_moral_procedure',
    'france_connect_plus_required',
    'robots_indexable',
    'admin_default_procedure_presentation_active',
    'admin_default_procedure_presentation_id',
    'api_entreprise_token_expiration_notice_sent_at',
    'combined_declarative_email',
    'api_entreprise_token_rejected_at',
  ]

  NEW_MAX_DUREE_CONSERVATION = Expired::DEFAULT_DOSSIER_RENTENTION_IN_MONTH

  # A value the original holds may no longer pass validation (a file type or a link
  # accepted under older rules): the clone drops it rather than failing.
  RESET_WHEN_INVALID_ATTRIBUTES = [:notice, :deliberation, :logo, :lien_dpo, :web_hook_url].freeze

  def clone(options: nil, admin:)
    options = default_options.merge(options || {})

    # the tree of the draft names the types de champ of this procedure, not their copies
    procedure = self.deep_clone(include: cloneable_associations(options, admin), except: [{ draft_revision: [:type_de_champ_tree] }]) do |original, kopy|
      ClonePiecesJustificativesService.clone_attachments(original, kopy)
    end

    procedure = initialize_clone_defaults(procedure, admin)

    procedure = apply_clone_options(procedure, options, admin)

    procedure.validate
    (procedure.errors.attribute_names & RESET_WHEN_INVALID_ATTRIBUTES).each { procedure.public_send("#{it}=", nil) }

    transaction do
      procedure.save!
      clone_type_de_champs(procedure, options, admin)
      clone_attestation_templates(procedure, options)
      clone_email_templates(procedure) if options[:clone_email_templates]
      APIToken.receive_clone(source: self, clone: procedure)
    end

    procedure.labels = [] if !options[:clone_labels]

    if !same_admin?(admin) || options[:cloned_from_library]
      procedure.draft_revision.public_root_type_de_champs.each do |tdc|
        tdc.update!(options: tdc.options.except(:old_pj)) if tdc.options.key?(:old_pj)
      end
    end

    new_defaut_groupe = procedure.groupe_instructeurs
      .find_by(label: defaut_groupe_instructeur.label) || procedure.groupe_instructeurs.first
    procedure.update!(defaut_groupe_instructeur: new_defaut_groupe)

    procedure.defaut_groupe_instructeur.instructeurs = [admin.instructeur] if !options[:clone_instructeurs] || !same_admin?(admin)

    Flipper.features.each do |feature|
      next if feature.enabled? # don't clone features globally enabled
      next if feature.percentage_of_time_value > 0 || feature.percentage_of_actors_value > 0 # don't clone percentage-based features
      next unless feature_enabled?(feature.key)

      Flipper.enable(feature.key, procedure)
    end

    procedure
  end

  private

  def same_admin?(admin)
    @same_admin ||= admin.owns?(self)
  end

  def initialize_clone_defaults(procedure, admin)
    procedure.claim_path!(admin, SecureRandom.uuid)
    procedure.aasm_state = :brouillon
    procedure.closed_at = nil
    procedure.unpublished_at = nil
    procedure.published_at = nil
    procedure.auto_archive_on = nil
    procedure.lien_notice = nil
    procedure.duree_conservation_etendue_par_ds = false
    if procedure.duree_conservation_dossiers_dans_ds > NEW_MAX_DUREE_CONSERVATION
      procedure.duree_conservation_dossiers_dans_ds = NEW_MAX_DUREE_CONSERVATION
      procedure.max_duree_conservation_dossiers_dans_ds = NEW_MAX_DUREE_CONSERVATION
    end
    procedure.estimated_dossiers_count = 0
    procedure.legacy_export_order = false
    procedure.published_revision = nil
    procedure.draft_revision.procedure = procedure
    procedure.ask_birthday = false # see issue #4242
    procedure.parent_procedure = self
    procedure.canonical_procedure = nil
    procedure.replaced_by_procedure = nil
    procedure.closing_reason = nil
    procedure.closing_details = nil
    procedure.closing_notification_brouillon = false
    procedure.closing_notification_en_cours = false
    procedure.template = false
    procedure.labels = labels.map(&:dup)
    procedure.routing_alert = false
    procedure.pro_connect_restriction = :none
    procedure.robots_indexable = true
    procedure.admin_default_procedure_presentation_active = false
    procedure.admin_default_procedure_presentation_id = nil
    procedure.api_entreprise_token_expiration_notice_sent_at = nil
    procedure.api_entreprise_token_rejected_at = nil
    procedure
  end

  def default_options
    {
      clone_administrateurs: true,
      clone_instructeurs: true,
      clone_champs: true,
      clone_annotations: true,
      clone_attestation_acceptation_template: true,
      clone_attestation_refus_template: true,
      clone_zones: true,
      clone_ineligibilite: true,
      clone_monavis_embed: true,
      clone_dossier_submitted_message: true,
      clone_accuse_lecture: true,
      clone_email_templates: true,
      clone_labels: true,
    }
  end

  def apply_clone_options(procedure, options, admin)
    procedure.cloned_from_library = options[:cloned_from_library]
    procedure.service = nil if !options[:clone_service] || !same_admin?(admin)
    procedure.libelle = options[:clone_libelle] if options[:clone_libelle].present?
    procedure.monavis_embed = nil if !options[:clone_monavis_embed]
    procedure.accuse_lecture = false if !options[:clone_accuse_lecture]
    procedure.experts_require_administrateur_invitation = false if !options[:clone_avis]
    procedure.api_entreprise_token = nil if !options[:clone_api_entreprise_token] || !same_admin?(admin)
    procedure.web_hook_url = nil if !same_admin?(admin)
    procedure.sva_svr = {} if !options[:clone_sva_svr] || sva_svr_rule_disabled?
    procedure.combined_declarative_email = true

    if !options[:clone_instructeurs] || !same_admin?(admin)
      procedure.routing_enabled = false
      procedure.instructeurs_self_management_enabled = false
      procedure.self_management_restricted_to_email_domain = true
      procedure.instructeurs_can_edit_dossiers = false
    end

    if options[:clone_dossier_submitted_message]
      procedure.draft_revision.dossier_submitted_message = active_revision.dossier_submitted_message.dup
    else
      procedure.draft_revision.dossier_submitted_message = nil
    end

    if !options[:clone_administrateurs] || !same_admin?(admin)
      procedure.administrateurs = [admin]
    else
      procedure.administrateurs = administrateurs
    end

    if !options[:clone_ineligibilite]
      procedure.draft_revision.ineligibilite_rules = nil
      procedure.draft_revision.ineligibilite_enabled = false
      procedure.draft_revision.ineligibilite_message = nil
    end

    if !same_admin?(admin)
      procedure.api_particulier_token = nil
      procedure.opendata = true
    end

    procedure
  end

  # The clone sends the combined email, which would never read the depose template
  # of a legacy declarative procedure: it stays behind, and the clone form says so.
  def cloneable_email_templates
    return custom_email_templates if !legacy_declarative_emails?

    custom_email_templates.where.not(type: Emails::DEPOSE_TYPES)
  end

  # The types de champ the draft lays out are copied, each keeping its stable
  # id, and the clone lays the copies out as the draft does: its tree, less
  # what the options leave behind, naming the copies.
  def clone_type_de_champs(procedure, options, admin)
    tree = draft_revision.type_de_champ_tree
    tree = TypeDeChampTree.new(
      public_children: options[:clone_champs] ? tree.public_children : [],
      private_children: options[:clone_annotations] ? tree.private_children : []
    )

    # from the oldest to the latest, as the tags tell apart the ones sharing a libellé
    copy_ids = TypeDeChamp.where(id: tree.type_de_champ_ids).order(:created_at, :id).to_h do |type_de_champ|
      copy = type_de_champ.deep_clone do |original, kopy|
        ClonePiecesJustificativesService.clone_attachments(original, kopy)
        CloneReferentielService.clone_referentiel(original, kopy, same_admin?(admin)) if original.type_champ == 'referentiel'
        kopy.procedure = procedure
      end
      copy.save!

      [type_de_champ.id, copy.id]
    end

    procedure.draft_revision.update_columns(type_de_champ_tree: tree.with_type_de_champ_ids(copy_ids))
  end

  # As the email templates below: copied once the clone is persisted, without
  # validation, so a template naming a champ removed since is cloned as is.
  def clone_attestation_templates(procedure, options)
    attestation_templates = [
      (attestation_acceptation_template if options[:clone_attestation_acceptation_template]),
      (attestation_refus_template if options[:clone_attestation_refus_template]),
    ]

    attestation_templates.compact.each do |attestation_template|
      copy = attestation_template.dup
      copy.procedure = procedure
      copy.save!(validate: false)
    end
  end

  # Copied once the clone is persisted: the tags validator resolves tags against
  # revisions in database, which don't exist before the save. Validation is
  # skipped so a template referencing a since-removed champ is cloned as is.
  def clone_email_templates(procedure)
    cloneable_email_templates.each do |email_template|
      copy = email_template.dup
      copy.procedure = procedure
      copy.save!(validate: false)
    end
  end

  def cloneable_associations(options, admin)
    associations = {
      draft_revision: {
        dossier_submitted_message: [],
      },
      procedure_tags: [],
    }

    if options[:clone_zones]
      associations[:zones] = []
    end

    if options[:clone_avis] && same_admin?(admin)
      associations[:experts_procedures] = []
    end

    if options[:clone_instructeurs] && same_admin?(admin)
      associations[:groupe_instructeurs] = [:instructeurs, :contact_information]
    end

    associations
  end
end
