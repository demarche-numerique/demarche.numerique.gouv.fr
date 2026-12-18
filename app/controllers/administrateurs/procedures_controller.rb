# frozen_string_literal: true

module Administrateurs
  class ProceduresController < AdministrateurController
    layout 'all', only: [:all, :administrateurs]
    respond_to :html, :xlsx

    before_action :retrieve_procedure, only: [:show, :update, :champs, :annotations, :modifications, :edit, :zones, :monavis, :update_monavis, :accuse_lecture, :update_accuse_lecture, :publication, :publish, :transfert, :close, :confirmation, :allow_expert_review, :allow_expert_messaging, :experts_require_administrateur_invitation, :reset_draft, :publish_revision, :check_path, :api_champ_columns, :commune_info, :path, :update_path, :rdv, :update_rdv, :pro_connect_restricted, :update_pro_connect_restricted, :enable_section_conditions]
    before_action :draft_valid?, only: [:apercu]
    after_action :reset_draft_procedure, only: [:update]

    ITEMS_PER_PAGE = 25

    def index
      @all_procedures = all_procedures
      @procedures_publiees = paginated_published_procedures
      @procedures_draft = paginated_draft_procedures
      @procedures_closed = paginated_closed_procedures
      @procedures_deleted = paginated_deleted_procedures
      @procedures_publiees_count = current_administrateur.procedures.publiees.count
      @procedures_draft_count = current_administrateur.procedures.brouillons.count
      @procedures_closed_count = current_administrateur.procedures.closes.count
      @procedures_deleted_count = current_administrateur.procedures.with_discarded.discarded.count
      @statut = params[:statut]
      @statut.blank? ? @statut = 'publiees' : @statut = params[:statut]
    end

    def apercu
      @dossier = procedure_without_control.draft_revision.dossier_for_preview(current_user).with_champs
      @tab = apercu_tab
      if @tab == 'dossier'
        @dossier.validate(:champs_public_value)
      else
        @dossier.validate(:champs_private_value)
      end
    end

    def new
      @procedure ||= Procedure.new(for_individual: true, no_gender: true)
    end

    SIGNIFICANT_DOSSIERS_THRESHOLD = 30

    def new_from_existing
      @grouped_procedures = nil
    end

    def search
      query = ActiveRecord::Base.sanitize_sql_like(params[:query])

      significant_procedure_ids = Procedure
        .publiees_ou_closes
        .where(hidden_at_as_template: nil)
        .where('unaccent(libelle) ILIKE unaccent(?)', "%#{query}%")
        .joins(:dossiers)
        .group("procedures.id")
        .having("count(dossiers.id) >= ?", SIGNIFICANT_DOSSIERS_THRESHOLD)
        .pluck('procedures.id')

      @grouped_procedures = Procedure
        .includes(:administrateurs, :service)
        .where(id: significant_procedure_ids)
        .group_by(&:organisation_name)
        .sort_by { |_, procedures| procedures.first.created_at }
    end

    def show
      @procedure = current_administrateur
        .procedures
        .with_attached_logo
        .with_attached_notice
        .with_attached_deliberation
        .includes(
          :published_dossier_submitted_message,
          :draft_dossier_submitted_message,
          :published_revision,
          :draft_revision,
          attestation_acceptation_template: [],
          attestation_refus_template: [],
          email_depose_templates: [],
          email_passe_en_instruction: [],
          email_accepte: [],
          email_refuse: [],
          email_classe_sans_suite: [],
          email_repasse_en_instruction: []
        )
        .find(params[:id])

      @procedure.validate(:publication)
    end

    def edit
    end

    def zones
      @zones = Zone.available_at(@procedure.published_or_created_at, current_administrateur.default_zones)
        .partition { |zone| zone.label == Zone::OTHER_ZONE }
        .then { |other_zone, zones| zones + other_zone }
    end

    def create
      new_procedure_params = { max_duree_conservation_dossiers_dans_ds: Expired::DEFAULT_DOSSIER_RENTENTION_IN_MONTH, no_gender: true }
        .merge(procedure_params)
        .merge(administrateurs: [current_administrateur])

      @procedure = Procedure.new(new_procedure_params)
      @procedure.draft_revision = @procedure.revisions.build

      if !@procedure.save
        flash.now.alert = @procedure.errors.full_messages
        render 'new'
      else
        @procedure.create_generic_labels
        flash.notice = 'Démarche enregistrée.'
        current_administrateur.instructeur.assign_to_procedure(@procedure)

        redirect_to champs_admin_procedure_path(@procedure)
      end
    end

    def update
      if !@procedure.update(procedure_params)
        flash.now.alert = @procedure.errors.full_messages
        if @procedure.errors[:zones].present?
          render 'zones'
        else
          render 'edit'
        end
      elsif @procedure.brouillon?
        flash.notice = 'Démarche modifiée. Tous les dossiers de cette démarche ont été supprimés.'
        redirect_to admin_procedure_path(id: @procedure.id)
      else
        flash.notice = 'Démarche modifiée.'
        redirect_to admin_procedure_path(id: @procedure.id)
      end
    end

    def clone_settings
      @procedure = Procedure.find(params[:procedure_id])
      @cloned_from_library = cloned_from_library?
      @is_same_admin = current_administrateur.owns?(@procedure)
      @clone_api_tokens = APIToken.reading_clones_of(@procedure).where.not(administrateur: current_administrateur).includes(:administrateur).order(:name).to_a if @is_same_admin
      @updated_email_templates = @procedure.custom_email_templates.exists?

      if @procedure.hidden_as_template? && !@is_same_admin
        flash.alert = "Cette démarche n’est pas clonable"
        redirect_to admin_procedures_path
      end
    end

    def clone
      procedure = Procedure.with_active_revision.find(params[:procedure_id])

      if procedure.hidden_as_template? && !current_administrateur.owns?(procedure)
        flash.alert = "Cette démarche n’est pas clonable"
        redirect_to admin_procedures_path and return
      end

      new_procedure = procedure.clone(options: clone_options_from_params, admin: current_administrateur)

      if new_procedure.valid?
        flash.notice = 'Démarche clonée. Pensez à vérifier les paramètres avant publication.'
        redirect_to admin_procedure_path(id: new_procedure.id)
      else
        if cloned_from_library?
          flash.alert = new_procedure.errors.full_messages
          redirect_to new_from_existing_admin_procedures_path
        else
          flash.alert = new_procedure.errors.full_messages
          redirect_to admin_procedures_path
        end
      end

    rescue ActiveRecord::RecordNotFound
      flash.alert = 'Démarche inexistante'
      redirect_to admin_procedures_path
    end

    def archive
      procedure = current_administrateur.procedures.find(params[:procedure_id])

      if procedure.update(closing_params)
        procedure.close!
        if (procedure.dossiers.not_archived.state_brouillon.present? || procedure.dossiers.not_archived.state_en_construction_ou_instruction.present?)
          redirect_to admin_procedure_closing_notification_path
        else
          flash.notice = "Démarche close"
          redirect_to admin_procedure_path(id: procedure.id)
        end
      else
        flash.alert = procedure.errors.full_messages
        redirect_to admin_procedure_close_path
      end

    rescue ActiveRecord::RecordNotFound
      flash.alert = 'Démarche inexistante'
      redirect_to admin_procedures_path
    end

    def closing_notification
      @procedure = current_administrateur.procedures.find(params[:procedure_id])
      @users_brouillon_count = @procedure.dossiers.not_archived.state_brouillon.count('distinct user_id')
      @users_en_cours_count = @procedure.dossiers.not_archived.state_en_construction_ou_instruction.count('distinct user_id')
    end

    def notify_after_closing
      @procedure = current_administrateur.procedures.find(params[:procedure_id])
      @procedure.update!(notification_closing_params)

      if (@procedure.closing_notification_brouillon? && params[:email_content_brouillon].blank?) || (@procedure.closing_notification_en_cours? && params[:email_content_en_cours].blank?)
        flash.alert = "Veuillez renseigner le contenu de l’email afin d’informer les usagers"
        redirect_to admin_procedure_closing_notification_path and return
      end

      if @procedure.closing_notification_brouillon?
        user_ids = @procedure.dossiers.not_archived.state_brouillon.pluck(:user_id).uniq
        content = params[:email_content_brouillon]
        SendClosingNotificationJob.perform_later(user_ids, content, @procedure)
        flash.notice = "Les emails sont en cours d’envoi"
      end

      if @procedure.closing_notification_en_cours?
        user_ids = @procedure.dossiers.not_archived.state_en_construction_ou_instruction.pluck(:user_id).uniq
        content = params[:email_content_en_cours]
        SendClosingNotificationJob.perform_later(user_ids, content, @procedure)
        flash.notice = "Les emails sont en cours d’envoi"
      end

      redirect_to admin_procedures_path
    end

    def destroy
      procedure = current_administrateur.procedures.find(params[:id])

      if procedure.can_be_deleted_by_administrateur?
        procedure.discard_and_keep_track!(current_administrateur)

        flash.notice = 'Démarche supprimée'
        redirect_to admin_procedures_draft_path
      else
        render json: {}, status: 403
      end
    end

    def restore
      procedure = current_administrateur.procedures.with_discarded.discarded.find(params[:id])
      procedure.restore(current_administrateur)
      flash.notice = t('administrateurs.index.restored', procedure_id: procedure.id)
      redirect_to admin_procedures_path
    end

    def monavis
    end

    def update_monavis
      @procedure.assign_attributes(procedure_params)
      if @procedure.validate(:publication) && @procedure.save
        flash.notice = 'Le code de Je Donne Mon Avis a bien été mis à jour'
        redirect_to admin_procedure_path(id: @procedure.id)
      else
        flash.now.alert = @procedure.errors.full_messages
        render 'monavis'
      end
    end

    def accuse_lecture
    end

    def update_accuse_lecture
      @procedure.update!(procedure_params)
    end

    def pro_connect_restricted
      @logged_in_with_pro_connect = Current.user_session.via_pro_connect?
    end

    def update_pro_connect_restricted
      level = params.dig(:procedure, :pro_connect_restriction).to_sym

      @procedure.enable_pro_connect_restriction!(level)

      flash.notice = case level
      when :none
        "La démarche n’est plus restreinte à ProConnect"
      when :instructeurs
        "La démarche est restreinte à ProConnect pour les administrateurs et instructeurs"
      when :all
        "La démarche est restreinte à ProConnect pour les administrateurs, instructeurs et dépositaires de dossiers"
      end

      redirect_to pro_connect_restricted_admin_procedure_path(@procedure)
    rescue ActiveRecord::RecordInvalid => e
      redirect_to pro_connect_restricted_admin_procedure_path(@procedure), alert: e.record.errors.full_messages
    end

    def rdv
    end

    def update_rdv
      @procedure.update!(procedure_params)
      flash.notice = @procedure.rdv_enabled? ? "La prise de rendez-vous est activée" : "La prise de rendez-vous est désactivée"
      redirect_to rdv_admin_procedure_path(@procedure)
    end

    def enable_section_conditions
      if @procedure.enable_section_conditions
        flash.notice = t('.enabled')
      else
        flash.alert = @procedure.errors.full_messages
      end

      redirect_back_or_to champs_admin_procedure_path(@procedure)
    rescue ActiveRecord::RecordInvalid => e
      redirect_back_or_to champs_admin_procedure_path(@procedure), alert: e.record.errors.full_messages
    end

    def modifications
      @revisions = @procedure.revisions.includes(administrateur: :user).to_a
      ProcedureRevision.preload_type_de_champs(@revisions.reject(&:draft?))
    end

    def publication
      @procedure = current_administrateur
        .procedures
        .with_active_revision
        .with_attached_logo
        .with_attached_notice
        .with_attached_deliberation
        .find(params[:procedure_id])

      if @procedure.auto_archive_on && !@procedure.auto_archive_on.future?
        flash.alert = "La date limite de dépôt des dossiers doit être postérieure à la date du jour pour réactiver la procédure. #{view_context.link_to('Veuillez la modifier', edit_admin_procedure_path(@procedure))}"
        redirect_to admin_procedure_path(@procedure)
      else
        @current_administrateur = current_administrateur
        @closed_procedures = current_administrateur.procedures.with_discarded.closes.map { |p| ["#{p.libelle} (#{p.id})", p.id] }.to_h
      end
    end

    def check_path
      path = publish_params[:path]
      @path_must_end_with_alpha_numeric = path.present? && !path.match?(/[a-z0-9]\z/)
      @path_available = @procedure.path_available?(path)
      @other_procedure = @procedure.other_procedure_with_path(path)

      respond_to do |format|
        format.turbo_stream do
          render :check_path
        end
      end
    end

    def path
    end

    def update_path
      new_path = publish_params[:path]
      other_procedure = @procedure.other_procedure_with_path(new_path)

      if other_procedure.present? && !current_administrateur.owns?(other_procedure)
        flash.alert = "Cette URL de démarche n’est pas disponible"
        return redirect_to [:admin, @procedure, :path]
      end

      @procedure.claim_path!(current_administrateur, new_path)

      if @procedure.save
        flash.notice = "L'URL de la démarche a bien été mise à jour"
        redirect_to admin_procedure_path(@procedure)
      else
        flash.alert = @procedure.errors.full_messages
        render :path
      end
    end

    def publish
      @procedure.assign_attributes(publish_params.except(:path))

      @procedure.publish_or_reopen!(current_administrateur, publish_params[:path])

      if params[:old_procedure].present? && @procedure.errors.empty?
        current_administrateur
          .procedures
          .with_discarded
          .closes
          .find(params[:old_procedure])
          .update!(replaced_by_procedure: @procedure)
      end

      # TO DO after data backfill add this condition before reset :
      # if @procedure.closing_reason.present?
      @procedure.reset_closing_params

      redirect_to admin_procedure_confirmation_path(@procedure)
    rescue ActiveRecord::RecordInvalid
      flash.alert = @procedure.errors.full_messages
      redirect_to admin_procedure_publication_path(@procedure)
    end

    def reset_draft
      @procedure.reset_draft_revision!
      flash.notice = 'Les modifications ont été annulées'
      redirect_to admin_procedure_path(@procedure)
    end

    def publish_revision
      @procedure.publish_revision!(current_administrateur)
      flash.notice = "Nouvelle version de la démarche publiée"

      redirect_to admin_procedure_path(@procedure)
    rescue ActiveRecord::RecordInvalid
      redirect_to admin_procedure_publication_path(@procedure)
    end

    def transfert
    end

    def close
      @published_procedures = current_administrateur.procedures.publiees.where.not(id: @procedure.id).to_h { |p| ["#{p.libelle} (#{p.id})", p.id] }
      @closing_reason_options = Procedure.closing_reasons.values.map { |reason| [t("activerecord.attributes.procedure.closing_reasons.#{reason}", app_name: Current.application_name), reason] }
    end

    def confirmation
    end

    def allow_expert_review
      @procedure.update!(allow_expert_review: !@procedure.allow_expert_review)
      flash.notice = @procedure.allow_expert_review? ? "Avis externes activés" : "Avis externes désactivés"
      redirect_to admin_procedure_experts_path(@procedure)
    end

    def allow_expert_messaging
      @procedure.update!(allow_expert_messaging: !@procedure.allow_expert_messaging)
      flash.notice = @procedure.allow_expert_messaging ? "Les experts ont accès à la messagerie" : "Les experts n’ont plus accès à la messagerie"
      redirect_to admin_procedure_experts_path(@procedure)
    end

    def transfer
      admin = Administrateur.by_email(params[:email_admin].downcase)
      if admin.nil?
        redirect_to admin_procedure_transfert_path(params[:procedure_id])
        flash.alert = "Envoi vers #{params[:email_admin]} impossible : cet administrateur n’existe pas"
      else
        procedure = current_administrateur.procedures.find(params[:procedure_id])
        procedure.clone(admin:)
        redirect_to admin_procedure_path(params[:procedure_id])
        flash.notice = "La démarche a correctement été clonée vers le nouvel administrateur."
      end
    end

    def experts_require_administrateur_invitation
      @procedure.update!(experts_require_administrateur_invitation: !@procedure.experts_require_administrateur_invitation)
      flash.notice = @procedure.experts_require_administrateur_invitation? ? "Les experts sont gérés par les administrateurs de la démarche" : "Les experts sont gérés par les instructeurs"
      redirect_to admin_procedure_experts_path(@procedure)
    end

    def champs
      TypeDeChamp.preload_attachments(@procedure.draft_revision.public_flat_type_de_champs)
    end

    def annotations
      TypeDeChamp.preload_attachments(@procedure.draft_revision.private_flat_type_de_champs)
    end

    def detail
      @procedure = Procedure.publiees_ou_closes.where(hidden_at_as_template: nil).find(params[:id])
      @show_detail = params[:show_detail]
      respond_to do |format|
        format.turbo_stream
      end
    end

    def all
      @filter = ProceduresFilter.new(current_administrateur, params)
      all_procedures = filter_procedures(@filter).map { |p| ProcedureDetail.new(p) }
      respond_to do |format|
        format.html do
          all_procedures = Kaminari.paginate_array(all_procedures.to_a, offset: 0, limit: ITEMS_PER_PAGE, total_count: all_procedures.count)
          @procedures = all_procedures.page(params[:page]).per(25)
        end
        format.xlsx do
          render xlsx: ProcedureDetail.to_xlsx(instances: all_procedures),
            filename: "demarches-#{@filter}"
        end
      end
    end

    def administrateurs
      @filter = ProceduresFilter.new(current_administrateur, params)
      pids = AdministrateursProcedure.select(:administrateur_id).where(procedure: filter_procedures(@filter).map { |p| p["id"] })
      @admins = Administrateur.includes(:user, :procedures).where(id: pids, procedures: { hidden_at_as_template: nil })
      @admins = @admins.where('unaccent(users.email) ILIKE unaccent(?)', "%#{@filter.email}%") if @filter.email.present?
      @admins = paginate(@admins, 'users.email')
    end

    def api_champ_columns
      if params[:stable_id].present?
        @type_de_champ = @procedure.draft_revision.type_de_champ(params[:stable_id])
      elsif params[:stub_type_champ].present?
        @type_de_champ = TypeDeChamp.new(type_champ: params[:stub_type_champ], libelle: 'Numéro SIRET')
      else
        raise ArgumentError.new "either a stable_id or a stub_type_champ, but we should know which one to build"
      end
      @column_labels = @type_de_champ.info_columns(procedure: @procedure)
    end

    def commune_info
    end

    def select_procedure
      return redirect_to admin_procedure_path(params[:procedure_id]) if params[:procedure_id].present?

      redirect_to admin_procedures_path
    end

    private

    def reset_draft_procedure
      @procedure.reset!
    end

    def all_procedures
      current_administrateur
        .procedures
        .kept
        .select(:id, :libelle, :created_at)
        .order(created_at: :desc)
    end

    def paginated_published_procedures
      paginate_procedures(current_administrateur
        .procedures
        .publiees
        .order(published_at: :desc))
    end

    def paginated_draft_procedures
      paginate_procedures(current_administrateur
        .procedures
        .brouillons
        .order(created_at: :desc))
    end

    def paginated_closed_procedures
      paginate_procedures(current_administrateur
        .procedures
        .closes
        .order(created_at: :desc))
    end

    def paginated_deleted_procedures
      paginate_procedures(current_administrateur
        .procedures
        .with_discarded
        .discarded
        .order(created_at: :desc))
    end

    def paginate_procedures(procedures)
      procedures
        .with_attached_logo
        .left_joins(groupe_instructeurs: :instructeurs)
        .includes(:procedure_paths)
        .select('procedures.*,
                          COUNT(DISTINCT groupe_instructeurs.id) AS groupe_instructeurs_count,
                          COUNT(DISTINCT instructeurs.id) AS instructeurs_count')
        .group('procedures.id')
        .page(params[:page])
        .per(ITEMS_PER_PAGE)
    end

    def filter_procedures(filter)
      if filter.service_siret.present?
        service = Service.find_by(siret: filter.service_siret)
        return Procedure.none if service.nil?
      end

      services = Service.where(departement: filter.service_departement) if filter.service_departement.present?

      procedures_result = Procedure.select(:id).left_joins(:procedures_zones).distinct.publiees_ou_closes
      procedures_result = procedures_result.where(procedures_zones: { zone_id: filter.zone_ids }) if filter.zone_ids.present?
      procedures_result = procedures_result.where(hidden_at_as_template: nil)
      procedures_result = procedures_result.where(aasm_state: filter.statuses) if filter.statuses.present?
      if filter.tags.present? && filter_applicable?(filter, :tags)
        tag_ids = ProcedureTag.where(name: filter.tags).pluck(:id).flatten

        if tag_ids.any?
          procedures_result = procedures_result
            .joins(:procedure_tags)
            .where(procedure_tags: { id: tag_ids })
            .distinct
        end
      end
      procedures_result = procedures_result.where(template: true) if filter.template? && filter_applicable?(filter, :template)
      procedures_result = procedures_result.where(published_at: filter.from_publication_date..) if filter.from_publication_date.present?
      procedures_result = procedures_result.where(service: service) if filter.service_siret.present?
      procedures_result = procedures_result.where(service: services) if services
      procedures_result = procedures_result.where(for_individual: filter.for_individual) if filter.for_individual.present? && filter_applicable?(filter, :for_individual)
      if filter.libelle.present? && filter_applicable?(filter, :libelle)
        if filter.libelle.match?(/\A\d+\z/)
          procedures_result = procedures_result.where(
            'unaccent(libelle) ILIKE unaccent(?) OR procedures.id = ?',
            "%#{filter.libelle}%", filter.libelle.to_i
          )
        else
          procedures_result = procedures_result.where('unaccent(libelle) ILIKE unaccent(?)', "%#{filter.libelle}%")
        end
      end
      if filter.email.present?
        procedures_result = procedures_result
          .joins(administrateurs_procedures: { administrateur: :user })
          .where('unaccent(users.email) ILIKE unaccent(?)', "%#{filter.email}%")
      end
      procedures_sql = procedures_result.to_sql

      sql = "select procedures.id, libelle, published_at, aasm_state, estimated_dossiers_count, template, array_agg(distinct latest_labels.name) filter (where latest_labels.name is not null) as latest_zone_labels from administrateurs_procedures inner join procedures on procedures.id = administrateurs_procedures.procedure_id left join procedures_zones ON procedures.id = procedures_zones.procedure_id left join zones ON zones.id = procedures_zones.zone_id left join (select zone_id, name from zone_labels where (zone_id, designated_on) in (select zone_id, max(designated_on) from zone_labels group by zone_id)) as latest_labels on zones.id = latest_labels.zone_id
      where procedures.id in (#{procedures_sql}) group by procedures.id order by published_at desc"
      ActiveRecord::Base.connection.execute(sql)
    end

    def paginate(result, ordered_by)
      result.page(params[:page]).per(ITEMS_PER_PAGE).order(ordered_by)
    end

    # A procedure-only filter (see ProceduresFilter::PROCEDURE_ONLY_FILTERS) only
    # applies on the "all" tab, since it describes the content of a procedure
    # rather than an administrative/relational property — it doesn't make sense
    # to restrict administrateurs by it.
    def filter_applicable?(filter, name)
      !filter.procedure_only_filter?(name) || action_name == 'all'
    end

    def draft_valid?
      if procedure_without_control.draft_revision.invalid?
        flash.alert = t('preview_unavailable', scope: 'administrateurs.procedures')
        redirect_back_or_to(champs_admin_procedure_path(procedure_without_control))
      end
    end

    def apercu_tab
      params[:tab] || 'dossier'
    end

    def procedure_without_control
      Procedure.find(params[:id])
    end

    def pro_connect_procedure_id
      params[:procedure_id] || params[:id]
    end

    def procedure_params
      editable_params = [
        :libelle,
        :description,
        :description_target_audience,
        :description_pj,
        :organisation,
        :direction,
        :lien_site_web,
        :cadre_juridique,
        :deliberation,
        :notice,
        :web_hook_url,
        :declarative_with_state,
        :logo,
        :auto_archive_on,
        :monavis_embed,
        :accuse_lecture,
        :duree_conservation_dossiers_dans_ds,
        :lien_dpo,
        :opendata,
        :rdv_enabled,
        :pro_connect_restriction,
        :robots_indexable,
        { zone_ids: [], procedure_tag_names: [] },
      ]

      editable_params << :piece_justificative_multiple if @procedure && !@procedure.piece_justificative_multiple?

      permited_params = if @procedure&.locked?
        params.require(:procedure).permit(*editable_params)
      else
        params.require(:procedure).permit(*editable_params, :for_individual)
      end
      if permited_params[:auto_archive_on].present?
        permited_params[:auto_archive_on] = Date.parse(permited_params[:auto_archive_on]) + 1.day
      end

      if permited_params[:procedure_tag_names].present?
        tag_ids = ProcedureTag.where(name: permited_params[:procedure_tag_names]).pluck(:id)
        permited_params[:procedure_tag_ids] = tag_ids
        permited_params.delete(:procedure_tag_names)
      end
      permited_params
    end

    def publish_params
      params.require(:procedure).permit(:path, :lien_site_web, :robots_indexable)
    end

    def closing_params
      closing_params = params.require(:procedure).permit(:closing_details, :closing_reason, :replaced_by_procedure_id)

      replaced_by_procedure_id = closing_params[:replaced_by_procedure_id]
      if replaced_by_procedure_id.present?
        if current_administrateur.procedures.find_by(id: replaced_by_procedure_id).blank?
          closing_params.delete(:replaced_by_procedure_id)
        end
      end
      closing_params
    end

    def notification_closing_params
      params.require(:procedure).permit(:closing_notification_brouillon, :closing_notification_en_cours)
    end

    def allow_decision_access_params
      params.require(:experts_procedure).permit(:allow_decision_access)
    end

    def clone_options_from_params
      options = params.dig(:procedure, :clone_options).permit(
        :champs,
        :annotations,
        :administrateurs,
        :instructeurs,
        :attestation_acceptation_template,
        :attestation_refus_template,
        :libelle,
        :zones,
        :service,
        :ineligibilite,
        :monavis_embed,
        :dossier_submitted_message,
        :accuse_lecture,
        :api_entreprise_token,
        :email_templates,
        :mail_templates,
        :sva_svr,
        :avis,
        :labels
      )
      {
        clone_champs: options[:champs] == '1',
        clone_annotations: options[:annotations] == '1',
        clone_administrateurs: options[:administrateurs] == '1',
        clone_instructeurs: options[:instructeurs] == '1',
        clone_attestation_acceptation_template: options[:attestation_acceptation_template] == '1',
        clone_attestation_refus_template: options[:attestation_refus_template] == '1',
        clone_zones: options[:zones] == '1',
        clone_service: options[:service] == '1',
        clone_ineligibilite: options[:ineligibilite] == '1',
        clone_monavis_embed: options[:monavis_embed] == '1',
        clone_dossier_submitted_message: options[:dossier_submitted_message] == '1',
        clone_accuse_lecture: options[:accuse_lecture] == '1',
        clone_api_entreprise_token: options[:api_entreprise_token] == '1',
        # mail_templates: the checkbox name of a form rendered before the rename
        clone_email_templates: [options[:email_templates], options[:mail_templates]].include?('1'),
        clone_sva_svr: options[:sva_svr] == '1',
        clone_avis: options[:avis] == '1',
        clone_labels: options[:labels] == '1',
        clone_libelle: params.fetch(:procedure)[:libelle],
        cloned_from_library: params[:from_new_from_existing],
      }
    end

    def cloned_from_library?
      params[:from_new_from_existing].present?
    end
  end
end
