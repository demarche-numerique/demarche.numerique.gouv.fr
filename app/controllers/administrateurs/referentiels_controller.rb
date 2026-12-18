# frozen_string_literal: true

module Administrateurs
  class ReferentielsController < AdministrateurController
    before_action :retrieve_procedure
    before_action :retrieve_type_de_champ
    before_action :retrieve_referentiel, except: [:edit, :update, :validate_url]
    before_action :ensure_exclusive_referentiel, only: [:update_autocomplete_configuration, :update_mapping_type_de_champ, :update_prefill_and_display_type_de_champ, :reset_mapping]
    before_action :reachable_referentiel?, only: [:mapping_type_de_champ, :autocomplete_configuration]
    layout 'empty_layout'

    def edit
      @referentiel = @type_de_champ.referentiel || @type_de_champ.build_referentiel(new_referentiel_params)
    end

    def update
      handle_referentiel_save(referentiel_to_write)
    end

    def configuration_error
    end

    def validate_url
      @referentiel = Referentiels::APIReferentiel.new(referentiel_params.slice(:url_tiptap, :test_data_tiptap))
      @referentiel.url_allowed?

      render turbo_stream: [
        turbo_stream.replace(
          'url-validation-feedback',
          partial: 'administrateurs/referentiels/url_validation_feedback',
          locals: { referentiel: @referentiel }
        ),
        turbo_stream.replace(
          'test-data-fields',
          partial: 'administrateurs/referentiels/test_data_fields',
          locals: { referentiel: @referentiel, test_data_tags: @referentiel.test_data_tags }
        ),
      ]
    end

    def update_autocomplete_configuration
      if @referentiel.update(autocomplete_configuration_params) && params[:commit].present?
        redirect_to mapping_type_de_champ_admin_procedure_referentiel_path(@procedure, @type_de_champ.stable_id), flash: { notice: "La configuration de l’autocomplete a bien été enregistrée" }
      else
        @referentiel.validate
        component = Referentiels::AutocompleteConfigurationComponent.new(referentiel: @referentiel, type_de_champ: @type_de_champ, procedure: @procedure)
        render turbo_stream: turbo_stream.replace(component.id, component)
      end
    end

    def autocomplete_configuration
    end

    def mapping_type_de_champ
    end

    # The form submits every property of the last test response: keep only those, merged with
    # their stored configuration (prefill and display of step 3).
    def update_mapping_type_de_champ
      submitted = referentiel_mapping_params

      if save_mapping(@type_de_champ.safe_referentiel_mapping.deep_merge(submitted).slice(*submitted.keys))
        redirect_to prefill_and_display_admin_procedure_referentiel_path(@procedure, @type_de_champ.stable_id), flash: { notice: "La configuration du mapping a bien été enregistrée" }
      else
        redirect_to mapping_type_de_champ_admin_procedure_referentiel_path(@procedure, @type_de_champ.stable_id), flash: { alert: "Une erreur est survenue" }
      end
    end

    def update_prefill_and_display_type_de_champ
      if save_mapping(@type_de_champ.safe_referentiel_mapping.deep_merge(referentiel_mapping_params))
        if @type_de_champ.public?
          redirect_to champs_admin_procedure_path(@procedure), flash: { notice: "La configuration du pré remplissage des champs et/ou affichage des données récupérées a bien été enregistrée" }
        else
          redirect_to annotations_admin_procedure_path(@procedure), flash: { notice: "La configuration du pré remplissage des champs et/ou affichage des données récupérées a bien été enregistrée" }
        end
      else
        redirect_to prefill_and_display_admin_procedure_referentiel_path(@procedure, @type_de_champ.stable_id), flash: { alert: "Une erreur est survenue" }
      end
    end

    def reset_mapping
      scope = params[:scope]
      raise ActionController::BadRequest unless RESET_MAPPING_KEYS.key?(scope)

      if scope == 'all'
        save_mapping({})
      else
        save_mapping(@type_de_champ.safe_referentiel_mapping.transform_values { it.except(*RESET_MAPPING_KEYS[scope]) })
      end

      redirect_back_or_to mapping_type_de_champ_admin_procedure_referentiel_path(@procedure, @type_de_champ.stable_id),
                         flash: { notice: "La configuration a bien été réinitialisée" }
    end

    private

    RESET_MAPPING_KEYS = {
      'all' => nil,
      'display' => [:display_instructeur, :display_usager],
      'prefill' => [:prefill, :prefill_stable_id],
    }.freeze

    # Le chemin de résultat suit le mapping : on le resynchronise à chaque enregistrement,
    # sans revalider un référentiel dont l'URL n'a pas bougé.
    def save_mapping(referentiel_mapping)
      return false if !@type_de_champ.update(referentiel_mapping:)

      @referentiel.result_path = @type_de_champ.referentiel_mapping_result_path
      @referentiel.save(validate: false)
    end

    def reachable_referentiel?
      if !ReferentielService.new(referentiel: @referentiel).validate_referentiel
        redirect_to configuration_error_admin_procedure_referentiel_path(@procedure, @type_de_champ.stable_id), flash: { alert: "Le référentiel n’est pas accessible" }
      end
    end

    def handle_referentiel_save(referentiel)
      url_changed = referentiel.url_tiptap_changed?
      auto_submitted = params[:commit].blank?
      saved = referentiel.configured? && referentiel.save

      if !auto_submitted
        referentiel.validate
      elsif url_changed
        referentiel.url_allowed?
      end

      if saved && !auto_submitted
        if referentiel.autocomplete?
          redirect_to autocomplete_configuration_admin_procedure_referentiel_path(@procedure, @type_de_champ.stable_id)
        else
          redirect_to mapping_type_de_champ_admin_procedure_referentiel_path(@procedure, @type_de_champ.stable_id)
        end
      else
        component = Referentiels::NewFormComponent.new(referentiel:, type_de_champ: @type_de_champ, procedure: @procedure)
        render turbo_stream: turbo_stream.replace(component.id, component)
      end
    end

    def referentiel_mapping_params
      permitted_mapping = {}

      params.require(:type_de_champ)
        .require(:referentiel_mapping)
        .each do |jsonpath_key, attributes|
          permitted_mapping[Referentiels::MappingFormBase.simili_to_jsonpath(jsonpath_key)] = attributes.permit(:type, :prefill_stable_id, :example_value, :libelle, :prefill, :display_instructeur, :display_usager).to_h
        end
      permitted_mapping
    end

    REFERENTIEL_ATTRIBUTES = [
      :mode, :hint, :url_tiptap, :authentication_method,
      { authentication_data: [:header, :value], test_data_tiptap: {} },
    ].freeze

    def referentiel_params
      params.require(:referentiel).permit(*REFERENTIEL_ATTRIBUTES)
    rescue ActionController::ParameterMissing
      {}
    end

    def retrieve_type_de_champ
      @type_de_champ = @procedure.draft_revision.find_and_ensure_exclusive_use(params[:stable_id])
      # a configuration page left open may target a field whose type has changed since
      return if @type_de_champ.referentiel?

      redirect_to champs_admin_procedure_path(@procedure), status: :see_other, alert: t('administrateurs.referentiels.not_a_referentiel')
    end

    def retrieve_referentiel
      @referentiel = @type_de_champ.referentiel
      raise ActiveRecord::RecordNotFound if @referentiel.nil?
    end

    # Le champ n'a pas encore de référentiel : on le construit, seul moment où `type`
    # est lu (la classe STI d'une ligne ne change plus après sa création). Sinon on
    # écrit sur le référentiel du champ, dupliqué s'il est partagé.
    def referentiel_to_write
      if @type_de_champ.referentiel.nil?
        @type_de_champ.build_referentiel(new_referentiel_params)
      else
        @type_de_champ.ensure_exclusive_referentiel!.tap { it.assign_attributes(referentiel_params) }
      end
    end

    # Le champ du brouillon est déjà exclusif (retrieve_type_de_champ) ; son référentiel
    # doit l'être aussi avant d'être modifié, sinon la révision publiée le verrait changer.
    def ensure_exclusive_referentiel
      @referentiel = @type_de_champ.ensure_exclusive_referentiel!
    end

    def new_referentiel_params
      attributes = params.fetch(:referentiel, {}).permit(:type, *REFERENTIEL_ATTRIBUTES).to_h
      attributes = attributes.merge(type: Referentiels::APIReferentiel) if !Referentiels::APIReferentiel.csv_available?
      attributes
    end

    def autocomplete_configuration_params
      params.require(:referentiel)
        .permit(:datasource, :tiptap_template)
    rescue ActionController::ParameterMissing
      {}
    end
  end
end
