# frozen_string_literal: true

module Instructeurs
  class ExportTemplatesController < InstructeurController
    before_action :set_procedure_and_groupe_instructeurs
    before_action :set_export_template, only: [:edit, :update, :destroy]
    before_action :ensure_legitimate_groupe_instructeur, only: [:create, :update]
    before_action :set_type_de_champs, only: [:new, :edit]
    before_action :set_preview_dossiers, only: [:new, :edit, :create, :update, :preview]

    def new
      @export_template = export_template
    end

    def create
      @export_template = ExportTemplate.new(export_template_params)

      if @export_template.save
        redirect_to [:export_templates, :instructeur, @procedure], notice: "Le modèle d’export #{@export_template.name} a bien été créé"
      else
        flash.now.alert = @export_template.errors.full_messages
        set_type_de_champs
        render :new, status: :unprocessable_content
      end
    end

    def edit
    end

    def update
      if @export_template.update(export_template_params)
        redirect_to [:export_templates, :instructeur, @procedure], notice: "Le modèle d’export #{@export_template.name} a bien été modifié"
      else
        flash.now.alert = @export_template.errors.full_messages
        set_type_de_champs
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if @export_template.destroy
        redirect_to [:export_templates, :instructeur, @procedure], notice: "Le modèle d’export #{@export_template.name} a bien été supprimé"
      else
        redirect_to [:export_templates, :instructeur, @procedure], alert: "Le modèle d’export #{@export_template.name} n’a pu être supprimé"
      end
    end

    def preview
      export_template = ExportTemplate.new(export_template_params)

      render turbo_stream: turbo_stream.replace('preview', partial: 'preview', locals: { procedure: @procedure, export_template:, dossier: @preview_dossier, preview_dossiers: @preview_dossiers })
    end

    private

    def export_template = @export_template ||= ExportTemplate.default(groupe_instructeur: @groupe_instructeurs.first, kind:)

    def kind = params[:kind] == 'zip' ? 'zip' : 'xlsx'

    def set_type_de_champs
      if export_template.tabular?
        @public_type_de_champs = @procedure.aggregated_type_de_champs.public_root_type_de_champs.reject(&:explication?)
        @private_type_de_champs = @procedure.aggregated_type_de_champs.private_root_type_de_champs.reject(&:explication?)
      end
    end

    def export_template_params
      params
        .require(:export_template)
        .permit(
          :name,
          :kind,
          :repetition_layout,
          :shared,
          :groupe_instructeur_id,
          :commentaires_attachments,
          :avis_attachments,
          :justificatif_motivation,
          dossier_folder: [:enabled, :template],
          export_pdf: [:enabled, :template],
          attestation: [:enabled, :template],
          pjs: [:stable_id, :enabled, :template],
          exported_columns: []
        )
    end

    def set_preview_dossiers
      groupe_instructeur_ids = @groupe_instructeurs.ids
      @preview_dossiers = @procedure.preview_dossiers(states: ExportTemplate::PREVIEW_DOSSIER_STATES, groupe_instructeur_ids:)
      @preview_dossier = @procedure.preview_dossier(params[:dossier_id], groupe_instructeur_ids:) ||
        @preview_dossiers.values.first&.first ||
        @procedure.dossiers.where(for_procedure_preview: true, user: current_user).first
      Current.user_session.count_seen_dossiers!([*@preview_dossiers.values.flatten, @preview_dossier].compact.map(&:id))
    end

    def set_procedure_and_groupe_instructeurs
      @procedure = current_instructeur.procedures.find(params[:procedure_id])
      @groupe_instructeurs = current_instructeur.groupe_instructeurs.where(procedure: @procedure)

      Sentry.set_tags(procedure: @procedure.id)
    end

    def set_export_template
      @export_template = ExportTemplate.where(groupe_instructeur: @groupe_instructeurs).find(params[:id])
    end

    def ensure_legitimate_groupe_instructeur
      return if export_template_params[:groupe_instructeur_id].in?(@groupe_instructeurs.map { _1.id.to_s })

      redirect_to [:export_templates, :instructeur, @procedure], alert: t('instructeurs.export_templates.team_denied')
    end
  end
end
