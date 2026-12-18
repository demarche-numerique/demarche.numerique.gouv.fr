# frozen_string_literal: true

module Administrateurs
  class GroupeInstructeursController < AdministrateurController
    include ActiveSupport::NumberHelper
    include EmailSanitizableConcern
    include Logic
    include GroupeInstructeursSignatureConcern
    include CsvParsingConcern
    include InstructeurEmailNotificationConcern

    before_action :ensure_not_super_admin!, only: [:add_instructeurs, :add_instructeur_to_all_groupes]

    ITEMS_PER_PAGE = 25

    def index
      @procedure = procedure
      @groupes_instructeurs = paginated_groupe_instructeurs

      @instructeurs = paginated_instructeurs
      @available_instructeur_emails = available_instructeur_emails
      @maybe_typos = flash[:maybe_typos]
    end

    def options
      @procedure = procedure
    end

    def simple_routing
      @procedure = procedure
    end

    def create_simple_routing
      @procedure = procedure
      stable_id = params[:create_simple_routing][:stable_id].to_i

      tdc = @procedure.active_revision.simple_routable_type_de_champs.find { |tdc| tdc.stable_id == stable_id }

      case tdc.type_champ
      when TypeDeChamp.type_champs.fetch(:departements)
        dep_column = tdc.columns(procedure_id: procedure.id)
          .find { it.try(:jsonpath) == '$.department_code' }
        tdc_options = APIGeoService.departement_options
        rule_operator = :ds_eq
        create_groups_from_territorial_tdc(tdc_options, stable_id, rule_operator, dep_column)
      when TypeDeChamp.type_champs.fetch(:communes), TypeDeChamp.type_champs.fetch(:epci), TypeDeChamp.type_champs.fetch(:address)
        dep_column = tdc.columns(procedure_id: procedure.id)
          .find { it.try(:jsonpath) == '$.department_code' }
        tdc_options = APIGeoService.departement_options
        rule_operator = :ds_in_departement
        create_groups_from_territorial_tdc(tdc_options, stable_id, rule_operator, dep_column)
      when TypeDeChamp.type_champs.fetch(:regions)
        region_column = tdc.columns(procedure_id: procedure.id)
          .find { it.try(:jsonpath) == '$.region_code' }
        rule_operator = :ds_eq
        tdc_options = APIGeoService.region_options
        create_groups_from_territorial_tdc(tdc_options, stable_id, rule_operator, region_column)
      when TypeDeChamp.type_champs.fetch(:pays)
        pays_column = tdc.canonical_column(procedure_id: procedure.id)
        rule_operator = :ds_eq
        tdc_options = APIGeoService.countries.map { ["#{_1[:code]} – #{_1[:name]}", _1[:code]] }
        create_groups_from_territorial_tdc(tdc_options, stable_id, rule_operator, pays_column)
      when TypeDeChamp.type_champs.fetch(:drop_down_list)
        tdc_options = tdc.options_for_select
        create_groups_from_drop_down_list_tdc(tdc, stable_id)
      end

      @procedure.update_all_groupes_rule_statuses

      @procedure.toggle_routing
      defaut = @procedure.defaut_groupe_instructeur

      if tdc_options.none? { _1.first == defaut.label }
        new_defaut = @procedure.reload.groupe_instructeurs_but_defaut.first
        @procedure.update!(defaut_groupe_instructeur: new_defaut)
        reaffecter_all_dossiers_to_defaut_groupe
        defaut.instructeurs.each { new_defaut.add(_1) }
        defaut.destroy!
      end

      procedure.update!(routing_alert: true) if procedure.dossiers.state_en_construction_ou_instruction.any?

      flash[:routing_mode] = 'simple'

      redirect_to admin_procedure_groupe_instructeurs_path(@procedure)
    end

    def wizard
      if params[:choice][:state] == 'custom_routing'
        configurate_custom_routing
      elsif params[:choice][:state] == 'routage_simple'
        redirect_to simple_routing_admin_procedure_groupe_instructeurs_path
      end
    end

    def configurate_custom_routing
      procedure.defaut_groupe_instructeur.update!(label: 'Groupe 1 (à renommer et configurer)')
      procedure.groupe_instructeurs
        .create({ label: 'Groupe 2 (à renommer et configurer)', instructeurs: [current_administrateur.instructeur] })

      procedure.update_all_groupes_rule_statuses

      procedure.toggle_routing

      procedure.update!(routing_alert: true) if procedure.dossiers.state_en_construction_ou_instruction.any?

      flash[:routing_mode] = 'custom'

      redirect_to admin_procedure_groupe_instructeurs_path(procedure)
    end

    def destroy_all_groups_but_defaut
      groupe_in_reaffectation = procedure.groupe_instructeurs.find(&:reaffectation_in_progress?)
      if groupe_in_reaffectation.present?
        flash.alert = t('administrateurs.groupe_instructeurs.reaffectation.destroy_in_progress', group_label: groupe_in_reaffectation.label)
        return redirect_to admin_procedure_groupe_instructeurs_path(procedure)
      end

      reaffecter_all_dossiers_to_defaut_groupe
      procedure.groupe_instructeurs_but_defaut.each(&:destroy!)
      procedure.update!(routing_enabled: false, routing_alert: false)
      procedure.defaut_groupe_instructeur.update!(
        routing_rule: nil,
        label: GroupeInstructeur::DEFAUT_LABEL,
        closed: false,
        contact_information: nil
      )
      flash.notice = 'Tous les groupes instructeurs ont été supprimés'
      redirect_to admin_procedure_groupe_instructeurs_path(procedure)
    end

    def show
      @procedure = procedure
      @groupe_instructeur = groupe_instructeur
      @instructeurs = paginated_instructeurs
      @available_instructeur_emails = available_instructeur_emails
      @maybe_typos = flash[:maybe_typos]
    end

    def create
      @groupe_instructeur = procedure
        .groupe_instructeurs
        .new({ instructeurs: [current_administrateur.instructeur] }.merge(groupe_instructeur_params))

      if @groupe_instructeur.save
        procedure.toggle_routing
        routing_notice = " et le routage a été activé" if procedure.groupe_instructeurs.active.size == 2
        redirect_to admin_procedure_groupe_instructeur_path(procedure, @groupe_instructeur),
          notice: "Le groupe d’instructeurs « #{@groupe_instructeur.label} » a été créé#{routing_notice}."
      else
        @procedure = procedure
        @instructeurs = paginated_instructeurs
        @groupes_instructeurs = paginated_groupe_instructeurs

        flash.now[:alert] = @groupe_instructeur.errors.full_messages
        render :index
      end
    end

    def update
      @groupe_instructeur = groupe_instructeur

      if @groupe_instructeur.update(groupe_instructeur_params)
        procedure.toggle_routing
        redirect_to admin_procedure_groupe_instructeur_path(procedure, groupe_instructeur),
          notice: "Le nom est à présent « #{@groupe_instructeur.label} »."
      else
        @procedure = procedure
        @instructeurs = paginated_instructeurs
        @available_instructeur_emails = available_instructeur_emails

        flash.now[:alert] = @groupe_instructeur.errors.full_messages
        render :show
      end
    end

    def update_state
      @groupe_instructeur = procedure.groupe_instructeurs.find(params[:groupe_instructeur_id])

      @groupe_instructeur.update!(closed: params[:closed])
      state_for_notice = @groupe_instructeur.closed ? 'désactivé' : 'activé'
      redirect_to admin_procedure_groupe_instructeur_path(procedure, @groupe_instructeur),
        notice: "Le groupe « #{@groupe_instructeur.label} » est #{state_for_notice}."
    end

    def destroy
      @groupe_instructeur = groupe_instructeur

      if @groupe_instructeur.reaffectation_in_progress?
        flash[:alert] = t('administrateurs.groupe_instructeurs.reaffectation.destroy_in_progress', group_label: @groupe_instructeur.label)
      elsif @groupe_instructeur.dossiers.present?
        flash[:alert] = "Impossible de supprimer un groupe avec des dossiers. Il faut le réaffecter avant"
      elsif procedure.groupe_instructeurs.one?
        flash[:alert] = "Suppression impossible : il doit y avoir au moins un groupe instructeur sur chaque procédure"
      elsif @groupe_instructeur.id == procedure.defaut_groupe_instructeur.id
        flash[:alert] = "Suppression impossible : le groupe « #{@groupe_instructeur.label} » est le groupe par défaut."
      else
        @groupe_instructeur.destroy!
        if procedure.groupe_instructeurs.active.one?
          procedure.toggle_routing
          procedure.update!(routing_alert: false)
          procedure.defaut_groupe_instructeur.update!(
            routing_rule: nil,
            label: GroupeInstructeur::DEFAUT_LABEL,
            closed: false,
            contact_information: nil
          )
          routing_notice = " et le routage a été désactivé"
        end
        flash[:notice] = "le groupe « #{@groupe_instructeur.label} » a été supprimé#{routing_notice}."
      end
      redirect_to admin_procedure_groupe_instructeurs_path(procedure)
    end

    def reaffecter_dossiers
      @procedure = procedure
      @groupe_instructeur = groupe_instructeur
      @groupes_instructeurs = @groupe_instructeur.other_groupe_instructeurs
    end

    def reaffecter
      target_group = procedure.groupe_instructeurs.find_by(id: params[:target_group])

      if target_group.nil?
        flash[:alert] = t('administrateurs.groupe_instructeurs.reaffectation.error')
        redirect_to reaffecter_dossiers_admin_procedure_groupe_instructeur_path(procedure, groupe_instructeur)
      elsif groupe_instructeur.start_reaffectation_to!(target_group)
        ReaffecterDossiersJob.perform_later(groupe_instructeur, target_group, current_administrateur)

        flash[:notice] = t('administrateurs.groupe_instructeurs.reaffectation.success', group_label: groupe_instructeur.label, target_group_label: target_group.label)
        redirect_to admin_procedure_groupe_instructeur_path(procedure, groupe_instructeur)
      else
        flash[:alert] = t('administrateurs.groupe_instructeurs.reaffectation.in_progress', group_label: groupe_instructeur.label, target_group_label: target_group.label)
        redirect_to admin_procedure_groupe_instructeur_path(procedure, groupe_instructeur)
      end
    end

    def reaffecter_all_dossiers_to_defaut_groupe
      procedure.groupe_instructeurs_but_defaut.each do |gi|
        gi.dossiers.find_each do |dossier|
          dossier.assign_to_groupe_instructeur(procedure.defaut_groupe_instructeur, DossierAssignment.modes.fetch(:auto), current_administrateur)
        end
      end
    end

    def add_instructeurs
      emails, maybe_typos, errors = parse_emails

      added_instructeurs, invalid_emails = groupe_instructeur.add_instructeurs(emails:)

      if invalid_emails.present?
        errors += [
          t('.wrong_address',
                    count: invalid_emails.size,
                    emails: emails_for_flash(invalid_emails)),
        ]
      end

      if added_instructeurs.present?
        flash[:notice] = if procedure.routing_enabled?
          t('.assignment',
            count: added_instructeurs.size,
            emails: emails_for_flash(added_instructeurs.map(&:email)),
            groupe: groupe_instructeur.label)
        else
          "Les instructeurs ont bien été affectés à la démarche"
        end

        notify_instructeurs(groupe_instructeur, added_instructeurs, current_administrateur)
      end

      flash[:alert] = errors.join(". ") if !errors.empty?

      @procedure = procedure
      @instructeurs = paginated_instructeurs
      @available_instructeur_emails = available_instructeur_emails

      if procedure.routing_enabled?
        @groupe_instructeur = groupe_instructeur
        redirect_to admin_procedure_groupe_instructeur_path(@procedure, @groupe_instructeur), flash: { maybe_typos: }
      else
        @groupes_instructeurs = paginated_groupe_instructeurs
        redirect_to admin_procedure_groupe_instructeurs_path(@procedure), flash: { maybe_typos: }
      end
    end

    def add_instructeur_to_all_groupes
      emails, maybe_typos, errors = parse_emails

      instructeur_groupes = Hash.new { |h, k| h[k] = [] }
      all_invalid_emails = Set.new
      procedure.groupe_instructeurs.active.each do |gi|
        added_instructeurs, invalid_emails = gi.add_instructeurs(emails:)
        added_instructeurs&.each { |instructeur| instructeur_groupes[instructeur] << gi }
        all_invalid_emails.merge(invalid_emails) if invalid_emails.present?
      end

      instructeur_groupes.each do |instructeur, groupes|
        notify_instructeur_added_in_many_groupes(instructeur, groupes)
      end

      if all_invalid_emails.any?
        errors += [t('.wrong_address', count: all_invalid_emails.size, emails: emails_for_flash(all_invalid_emails.to_a))]
      end

      if instructeur_groupes.any?
        flash[:notice] = t('.add_all_groupes_assignment',
          count: instructeur_groupes.size,
          emails: emails_for_flash(instructeur_groupes.keys.map(&:email)))
      end

      flash[:alert] = errors.join(". ") if errors.any?
      redirect_to admin_procedure_groupe_instructeurs_path(procedure), flash: { maybe_typos: }
    end

    def remove_instructeur_from_all_groupes
      emails = params['emails'].presence || []
      emails = emails.map { EmailSanitizer.sanitize(_1) }

      fully_removed_instructeurs = []
      partially_removed_instructeurs = []

      emails.each do |email|
        instructeur = Instructeur.by_email(email)
        next if instructeur.nil?

        removed_from_groupes = []
        procedure.groupe_instructeurs.active.each do |gi|
          next if !gi.instructeurs.include?(instructeur)
          next if gi.instructeurs.one?

          gi.remove(instructeur)
          removed_from_groupes << gi
        end

        next if removed_from_groupes.empty?

        still_assigned = instructeur.groupe_instructeurs.where(procedure:).any?

        GroupeInstructeurMailer
          .notify_removed_instructeur_from_many_groupes(procedure, removed_from_groupes, instructeur, current_administrateur.email, still_assigned)
          .deliver_later

        if still_assigned
          partially_removed_instructeurs << instructeur
        else
          fully_removed_instructeurs << instructeur
        end
      end

      if fully_removed_instructeurs.any?
        flash[:notice] = t('.remove_all_groupes_assignment',
          count: fully_removed_instructeurs.size,
          emails: emails_for_flash(fully_removed_instructeurs.map(&:email)))
      end

      if partially_removed_instructeurs.any?
        flash[:alert] = t('.remove_all_groupes_partial',
          count: partially_removed_instructeurs.size,
          emails: emails_for_flash(partially_removed_instructeurs.map(&:email)))
      end

      redirect_to admin_procedure_groupe_instructeurs_path(procedure)
    end

    def remove_instructeur
      if groupe_instructeur.instructeurs.one?
        flash[:alert] = "Suppression impossible : il doit y avoir au moins un instructeur dans le groupe"
      else
        instructeur = groupe_instructeur.instructeurs.find_by(id: instructeur_id)

        if groupe_instructeur.remove(instructeur)
          flash[:notice] = if instructeur.in?(procedure.instructeurs)
            "L’instructeur « #{instructeur.email} » a été retiré du groupe."
          else
            "L’instructeur a bien été désaffecté de la démarche"
          end
          GroupeInstructeurMailer
            .notify_removed_instructeur(groupe_instructeur, instructeur, current_administrateur.email)
            .deliver_later
        else
          flash[:alert] = if procedure.routing_enabled?
            if instructeur.present?
              "L’instructeur « #{instructeur.email} » n’est pas dans le groupe."
            else
              "L’instructeur n’est pas dans le groupe."
            end
          else
            "L’instructeur n’est pas affecté à la démarche"
          end
        end
      end

      if procedure.routing_enabled?
        redirect_to admin_procedure_groupe_instructeur_path(procedure, groupe_instructeur)
      else
        redirect_to admin_procedure_groupe_instructeurs_path(procedure)
      end
    end

    def update_instructeurs_self_management_enabled
      procedure.update!(instructeurs_self_management_enabled_params)

      redirect_to options_admin_procedure_groupe_instructeurs_path(procedure),
      notice: "L’autogestion des instructeurs est #{procedure.instructeurs_self_management_enabled? ? "activée" : "désactivée"}."
    end

    def update_self_management_restricted_to_email_domain
      procedure.update!(self_management_restricted_to_email_domain_params)

      redirect_to options_admin_procedure_groupe_instructeurs_path(procedure),
      notice: procedure.self_management_restricted_to_email_domain? ? t('.restricted') : t('.unrestricted')
    end

    def update_instructeurs_can_edit_dossiers
      procedure.update!(instructeurs_can_edit_dossiers_params)

      redirect_to options_admin_procedure_groupe_instructeurs_path(procedure),
      notice: "La modification des dossiers usagers par les instructeurs est #{procedure.instructeurs_can_edit_dossiers? ? "activée" : "désactivée"}."
    end

    def import
      begin
        csv_content = parse_csv_upload(csv_file)
      rescue InvalidCsv => e
        flash_message_for_invalid_csv(csv_error_message(e))
      else
        if csv_content.first.has_key?("groupe") && csv_content.first.has_key?("email")
          groupes_emails = csv_content.map { |r| r.to_h.slice('groupe', 'email') }

          groupes_by_instructeur, invalid_emails, preserved_groupes, removed_groupes_by_instructeur = InstructeursImportService.import_groupes(procedure, groupes_emails, overwrite: params[:overwrite] == '1', administrateur: current_administrateur)

          groupes_by_instructeur.each do |instructeur, groupes|
            notify_instructeur_added_in_many_groupes(instructeur, groupes)
          end

          removed_groupes_by_instructeur.each do |instructeur, removed_from_groupes|
            still_assigned = instructeur.groupe_instructeurs.where(procedure:).any?
            GroupeInstructeurMailer
              .notify_removed_instructeur_from_many_groupes(procedure, removed_from_groupes, instructeur, current_administrateur.email, still_assigned)
              .deliver_later
          end

          flash_message_for_import(invalid_emails, preserved_groupes)

        elsif csv_content.first.has_key?("email") && !csv_content.map(&:to_h).first.keys.many? && procedure.groupe_instructeurs.one?
          instructors_emails = csv_content.map(&:to_h)

          added_instructeurs, invalid_emails, removed_instructeurs = InstructeursImportService.import_instructeurs(procedure, instructors_emails, overwrite: params[:overwrite] == '1')
          if added_instructeurs.present?
            notify_instructeurs(groupe_instructeur, added_instructeurs, current_administrateur)
          end

          removed_instructeurs.each do |instructeur|
            GroupeInstructeurMailer
              .notify_removed_instructeur(groupe_instructeur, instructeur, current_administrateur.email)
              .deliver_later
          end
          flash_message_for_import(invalid_emails)
        else
          flash_message_for_invalid_csv
        end
      end

      redirect_to admin_procedure_groupe_instructeurs_path(procedure)
    end

    def export_groupe_instructeurs
      groupe_instructeurs = procedure.groupe_instructeurs.includes(instructeurs: :user)

      data = CSV.generate(headers: true) do |csv|
        column_names = ["Groupe", "Email"]
        csv << column_names
        groupe_instructeurs.each do |gi|
          gi.instructeurs.each do |instructeur|
            csv << [gi.label, instructeur.email]
          end
        end
      end

      respond_to do |format|
        format.csv { send_data data, filename: "#{procedure.id}-groupe-instructeurs-#{Date.today}.csv" }
      end
    end

    def export_contact_informations
      groupe_instructeurs = procedure.groupe_instructeurs.includes(:contact_information)

      data = CSV.generate(headers: true) do |csv|
        column_names = ["Groupe", "Nom_du_service", "Adresse_electronique_de_contact", "Lien_de_contact", "Telephone", "Horaires", "Adresse_postale"]
        csv << column_names
        groupe_instructeurs.each do |gi|
          contact = gi.contact_information
          if contact.present?
            csv << [
              gi.label,
              contact.nom,
              contact.email,
              contact.contact_link,
              contact.telephone,
              contact.horaires,
              contact.adresse,
            ]
          else
            csv << [gi.label, *Array.new(column_names.size - 1)]
          end
        end
      end

      respond_to do |format|
        format.csv { send_data data, filename: "#{procedure.id}-contact-informations-#{Date.today}.csv" }
      end
    end

    def import_contact_informations
      begin
        csv_content = parse_csv_upload(csv_file, remove_empty_values: false)
      rescue InvalidCsv => e
        flash[:alert] = csv_error_message(e)
      else
        required_headers = %w[groupe nom_du_service adresse_electronique_de_contact telephone horaires adresse_postale]

        if (required_headers - csv_content.first.keys).empty?
          import_contact_informations_from_csv(csv_content)
        else
          flash[:alert] = "Importation impossible : le fichier CSV doit contenir les colonnes #{required_headers.join(', ')}"
        end
      end

      redirect_to admin_procedure_groupe_instructeurs_path(procedure)
    end

    def bulk_route
      BulkRouteJob.perform_later(procedure)

      flash[:notice] = "Le routage des dossiers est lancé."

      redirect_to admin_procedure_groupe_instructeurs_path(procedure)
    end

    private

    def closed_params?
      params[:closed] == "1"
    end

    def import_contact_informations_from_csv(csv_content)
      updated_groups = []
      not_found_groups = []
      failed_groups = []
      groups = procedure.groupe_instructeurs.index_by(&:label)

      csv_content.each do |row|
        group_label = row['groupe']&.strip
        next if group_label.blank?

        groupe_instructeur = groups[group_label]

        if groupe_instructeur.nil?
          not_found_groups << group_label
          next
        end

        contact_info = groupe_instructeur.contact_information || groupe_instructeur.build_contact_information

        contact_info.assign_attributes(
          nom: row['nom_du_service']&.strip,
          email: row['adresse_electronique_de_contact']&.strip,
          telephone: row['telephone']&.strip,
          horaires: row['horaires']&.strip,
          adresse: row['adresse_postale']&.strip
        )
        contact_info.contact_link = row['lien_de_contact']&.strip if row.key?('lien_de_contact')

        if contact_info.save
          updated_groups << group_label
        else
          failed_groups << group_label
        end
      end

      if updated_groups.any?
        flash[:notice] = "Les informations de contact ont été importées pour #{updated_groups.uniq.count} groupe(s)."
      end

      alerts = []
      alerts << "Les groupes suivants n’ont pas été trouvés : #{not_found_groups.join(', ')}" if not_found_groups.any?
      alerts << "Les informations de contact n’ont pas pu être importées pour les groupes suivants : #{failed_groups.join(', ')}" if failed_groups.any?
      flash[:alert] = alerts.join(" ") if alerts.any?
    end

    def procedure
      current_administrateur
        .procedures
        .includes(:groupe_instructeurs)
        .find(params[:procedure_id])
    end

    def groupe_instructeur
      if params[:id].present?
        procedure.groupe_instructeurs.find(params[:id])
      else
        procedure.defaut_groupe_instructeur
      end
    end

    def instructeur_id
      params[:instructeur][:id]
    end

    def groupe_instructeur_params
      params.require(:groupe_instructeur).permit(:label)
    end

    def signature_params
      params.require(:groupe_instructeur).permit(:signature)
    end

    def paginated_groupe_instructeurs
      groupes = if params[:q].present?
        query = ActiveRecord::Base.sanitize_sql_like(params[:q])

        procedure
          .groupe_instructeurs
          .where('unaccent(label) ILIKE unaccent(?)', "%#{query}%")
      else
        procedure.groupe_instructeurs
      end

      groupes = groupes.includes(:contact_information)

      if params[:filter] == '1'
        groupes = Kaminari.paginate_array(groupes.filter(&:routing_to_configure?))
      end

      groupes
        .page(params[:page])
        .per(ITEMS_PER_PAGE)
    end

    def paginated_instructeurs
      groupe_instructeur
        .instructeurs
        .page(params[:page])
        .per(ITEMS_PER_PAGE)
        .order(:email)
    end

    def available_instructeur_emails
      all = current_administrateur.instructeurs.map(&:email)
      assigned = groupe_instructeur.instructeurs.map(&:email)
      (all - assigned).sort
    end

    def csv_file
      params[:csv_file]
    end

    def instructeurs_self_management_enabled_params
      params.require(:procedure).permit(:instructeurs_self_management_enabled)
    end

    def self_management_restricted_to_email_domain_params
      params.require(:procedure).permit(:self_management_restricted_to_email_domain)
    end

    def instructeurs_can_edit_dossiers_params
      params.require(:procedure).permit(:instructeurs_can_edit_dossiers)
    end

    def hide_instructeurs_email_params
      params.require(:procedure).permit(:hide_instructeurs_email)
    end

    def routing_enabled_params
      { routing_enabled: params.require(:routing) == 'enable' }
    end

    def flash_message_for_import(invalid_emails, preserved_groupes = [])
      messages = []

      if invalid_emails.present?
        messages << "Import terminé. Cependant les adresses électroniques suivantes ne sont pas prises en compte : #{emails_for_flash(invalid_emails)}"
      end

      if preserved_groupes.present?
        messages << "Les groupes suivants ont été conservés car des dossiers leur sont affectés : #{preserved_groupes.join(', ')}. Veuillez réaffecter les dossiers si vous souhaitez supprimer ces groupes."
      end

      if messages.any?
        flash[:alert] = messages.join(' ')
      else
        flash[:notice] = "La liste des instructeurs a été importée avec succès"
      end
    end

    def flash_message_for_invalid_csv(reason = t('administrateurs.groupe_instructeurs.import.invalid_csv'))
      template = t(
        'administrateurs.groupe_instructeurs.import.csv_template_html',
        without_routing_link: view_context.link_to(t('administrateurs.groupe_instructeurs.import.without_routing_link'), "/csv/import-instructeurs-test.csv"),
        with_routing_link: view_context.link_to(t('administrateurs.groupe_instructeurs.import.with_routing_link'), "/csv/#{I18n.locale}/import-groupe-test.csv")
      )
      flash[:alert] = "#{reason} #{template}"
    end

    def create_groups_from_territorial_tdc(tdc_options, stable_id, rule_operator, column)
      tdc_options.each do |label, code|
        routing_rule = if column_mode?
          ds_eq(champ_column_value(column), constant(code))
        else
          send(rule_operator, champ_value(stable_id), constant(code))
        end

        @procedure
          .groupe_instructeurs
          .find_or_create_by(label: label)
          .update(instructeurs: [current_administrateur.instructeur], routing_rule:)
      end
    end

    def create_groups_from_drop_down_list_tdc(tdc, stable_id)
      tdc_options = tdc.options_for_select

      source = if column_mode?
        champ_column_value(tdc.canonical_column(procedure_id: procedure.id))
      else
        champ_value(stable_id)
      end

      tdc_options.each do |label, code|
        if code == Champs::DropDownListChamp::OTHER
          label = 'Autre'
        end

        routing_rule = ds_eq(source, constant(code))

        @procedure
          .groupe_instructeurs
          .find_or_create_by(label:)
          .update(instructeurs: [current_administrateur.instructeur], routing_rule:)
      end
    end

    def column_mode?
      !procedure.champ_value_in_condition?
    end
  end
end
