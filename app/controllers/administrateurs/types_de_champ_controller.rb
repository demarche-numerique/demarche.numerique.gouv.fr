# frozen_string_literal: true

module Administrateurs
  class TypesDeChampController < AdministrateurController
    include ActiveSupport::NumberHelper
    include CsvParsingConcern

    before_action :retrieve_procedure

    include SimpliscoreConcern

    # A request the editor of another tab made impossible: the place a type de
    # champ was to take is gone. The page shows the form as it is.
    rescue_from TypeDeChampTree::EditError do
      render turbo_stream: turbo_stream.refresh
    end

    def create
      # the side of the form it is asked on: an edit refused still reads its errors
      @private = type_de_champ_create_params[:private].to_s == 'true'

      editing do
        type_de_champ = draft.add_type_de_champ(type_de_champ_create_params)

        if type_de_champ.errors.empty?
          @focused = type_de_champ
          edited(type_de_champ)
        else
          flash.alert = type_de_champ.errors.full_messages
        end
      end
    end

    # the properties of a type de champ, for the drawer of the editor
    def edit
      @type_de_champ = draft.type_de_champ(params[:stable_id])
      raise ActiveRecord::RecordNotFound if @type_de_champ.nil?

      redirect_to helpers.type_de_champ_properties_path(@procedure, @type_de_champ) if !turbo_frame_request?
    end

    def update
      if referentiel_file.present?
        import_referentiel
        return render_edited
      end

      editing do
        type_de_champ = draft.type_de_champ(params[:stable_id]) || raise(ActiveRecord::RecordNotFound)
        was_prefill_with_fc_information = prefill_with_fc_information?(type_de_champ)
        type_champ_was = type_de_champ.type_champ
        referentiel_url_stable_ids = type_de_champ.stable_ids_used_in_referentiel_url
        type_de_champ = draft.update_type_de_champ(params[:stable_id], type_de_champ_update_params(type_de_champ))

        if type_de_champ.errors.empty?
          # every date tells whether another one is prefilled
          touched = was_prefill_with_fc_information != prefill_with_fc_information?(type_de_champ) ? draft.type_de_champs.filter(&:date?) : []
          # what the url of its reference dataset read is unlocked by a type change
          touched |= type_de_champs_for(referentiel_url_stable_ids) if type_de_champ.type_champ != type_champ_was
          edited(type_de_champ, touched: touched | self_and_following(type_de_champ))
          @properties = properties_component_from(type_de_champ)
        else
          errors = type_de_champ.errors.full_messages
          # as the draft has it: the one that failed to save may be of another type
          type_de_champ = draft.type_de_champ(params[:stable_id])
          edited(type_de_champ, touched: [type_de_champ])
          refused(type_de_champ, errors)
        end
      end
    end

    def piece_justificative_template
      type_de_champ = draft.find_and_ensure_exclusive_use(params[:stable_id])

      if type_de_champ.piece_justificative_template.attach(params[:blob_signed_id])
        edited(type_de_champ, touched: [type_de_champ])
        @properties = properties_component_from(type_de_champ)

        render_edited
      else
        render json: { errors: type_de_champ.errors.full_messages }, status: 422
      end
    end

    def notice_explicative
      type_de_champ = draft.find_and_ensure_exclusive_use(params[:stable_id])

      if type_de_champ.notice_explicative.attach(params[:blob_signed_id])
        edited(type_de_champ, touched: [type_de_champ])
        @properties = properties_component_from(type_de_champ)

        render_edited
      else
        render json: { errors: type_de_champ.errors.full_messages }, status: 422
      end
    end

    # To a place of its block: first of it ("first"), first of one of its header
    # sections ("first:<stable id>"), or after another type de champ
    # ("after:<stable id>"), in the list of what holds that one.
    def move
      where, target_stable_id = params.require(:place).split(':')

      editing do
        type_de_champ = case where
        when 'after' then draft.move_type_de_champ(params[:stable_id], after_stable_id: target_stable_id)
        when 'first' then draft.move_type_de_champ(params[:stable_id], parent_stable_id: target_stable_id || draft.type_de_champ(params[:stable_id])&.enclosing_repetition&.stable_id)
        else raise ActionController::BadRequest
        end

        edited(type_de_champ, touched: [type_de_champ])
        @focused_control = helpers.dom_id(type_de_champ, :move_to_place)
      end
    end

    def move_up = move_with(:up) { draft.move_up_type_de_champ(it) }
    def move_down = move_with(:down) { draft.move_down_type_de_champ(it) }

    def destroy
      editing do
        # what the url of its reference dataset read is unlocked
        referentiel_url_stable_ids = draft.type_de_champ(params[:stable_id])&.stable_ids_used_in_referentiel_url || []
        edited(draft.remove_type_de_champ(params[:stable_id]), touched: type_de_champs_for(referentiel_url_stable_ids))
      end
    end

    def nullify_referentiel
      type_de_champ = draft.find_and_ensure_exclusive_use(params[:stable_id])
      type_de_champ.update!(referentiel_id: nil)

      edited(type_de_champ, touched: self_and_following(type_de_champ))
      @properties = properties_component_from(type_de_champ)
      render_edited
    end

    def import_referentiel
      csv_content = parse_csv_upload(referentiel_file, keep_original_headers: true, strict: true)
      raise InvalidCsv.new(:too_many_lines) if csv_content.size > CSV_MAX_LINES

      type_de_champ = draft.find_and_ensure_exclusive_use(params[:stable_id])

      headers = csv_content.first.keys
      digest = Digest::SHA256.hexdigest(csv_content.to_json)

      ActiveRecord::Base.transaction do
        referentiel = type_de_champ.create_referentiel!(
          name: referentiel_file.original_filename,
          headers: headers,
          type: 'Referentiels::CsvReferentiel',
          digest: digest
        )

        items_to_insert = csv_content.map do |row|
          normalized_row = row.transform_values { ValueNormalizer.normalize(_1) }

          {
            data: { row: normalized_row.transform_keys { Referentiel.header_to_path(_1) } },
            referentiel_id: referentiel.id,
          }
        end

        ReferentielItem.insert_all(items_to_insert)
      end

      edited(type_de_champ, touched: self_and_following(type_de_champ))
      @properties = properties_component_from(type_de_champ)
    rescue InvalidCsv => e
      type_de_champ = draft.type_de_champ(params[:stable_id]) || raise(ActiveRecord::RecordNotFound)
      edited(type_de_champ, touched: [type_de_champ])
      refused(type_de_champ, csv_error_message(e))
    end

    private

    # Runs an edit of the draft and renders what it changes on the page: the
    # blocks are read before it, to tell. A refused edit leaves the form as it
    # is, and says why.
    def editing
      @blocks_before = draft.type_de_champs.group_by { block_key(it) }.transform_values { TypesDeChampEditor::BlockChanges::Snapshot.of(it) }

      begin
        yield
      rescue RevisionEditConcern::RefusedError => e
        type_de_champ = draft.type_de_champ(params[:stable_id])

        if type_de_champ
          edited(type_de_champ, touched: [type_de_champ])
          refused(type_de_champ, e.message)
        else
          flash.alert = e.message
        end
      end

      render_edited
    end

    # every edit answers with the same stream
    def render_edited
      respond_to { |format| format.turbo_stream { render :edited } }
    end

    # The list item of the one moved is taken out and rendered again where it
    # sits by now. Its card gets the focus back, on the button which moved it,
    # or on the one for the way back when it reached the end.
    def move_with(direction)
      editing do
        type_de_champ = yield params[:stable_id]

        edited(type_de_champ, touched: [type_de_champ])
        @focused_control = TypesDeChampEditor::CardFooterComponent.focus_after_move(type_de_champ, direction)
      end
    end

    # Where the edit took place: its block, as the draft lays it out by now,
    # for what the stream brings up to date. A type de champ removed tells
    # where it sat.
    #
    # touched: the types de champ to show again as they are, wherever they sit.
    def edited(type_de_champ, touched: [])
      @private = type_de_champ.private?
      @repetition = draft.type_de_champ(type_de_champ.enclosing_repetition.stable_id) if type_de_champ.in_repetition?
      @type_de_champs = if @repetition
        @repetition.flat_children
      elsif @private
        draft.private_root_type_de_champs
      else
        draft.public_root_type_de_champs
      end

      after = TypesDeChampEditor::BlockChanges::Snapshot.of(@type_de_champs)
      # no block read before: an edit which leaves every type de champ in its place
      before = @blocks_before ? @blocks_before.fetch(block_key(type_de_champ)) { TypesDeChampEditor::BlockChanges::Snapshot.of([]) } : after
      @changes = TypesDeChampEditor::BlockChanges.new(before:, after:, touched: touched.map(&:stable_id))
      @touched = touched.filter { after.include?(it.stable_id) }
      @touched_elsewhere = touched - @touched
      # the header sections which hold more or less than they did
      @recounted = @type_de_champs.filter { it.header_section? && before.include?(it.stable_id) && before.with_held(it.stable_id).size != after.with_held(it.stable_id).size }

      # a repetition shows the files of what it holds
      TypeDeChamp.preload_attachments([*@type_de_champs.flat_map { it.repetition? ? [it, *it.flat_children] : [it] }, *@touched_elsewhere])
    end

    # The drawer says why when the edit came from it: a flash would show behind
    # it, and take the focus out of it. The card says it too.
    def refused(type_de_champ, errors)
      @errors = { type_de_champ.stable_id => Array(errors).to_sentence }

      if action_name.in?(['create', 'destroy', 'move', 'move_up', 'move_down'])
        flash.alert = errors
      else
        @refused = true
        @properties = properties_component_from(type_de_champ, errors: Array(errors).to_sentence)
      end
    end

    def type_de_champs_for(stable_ids)
      stable_ids.filter_map { draft.type_de_champ(it) }
    end

    def block_key(type_de_champ)
      [type_de_champ.private?, type_de_champ.enclosing_repetition&.stable_id]
    end

    # itself and what comes after it in its block: what may read it in a condition
    def self_and_following(type_de_champ)
      type_de_champ.flat_siblings.drop_while { it.stable_id != type_de_champ.stable_id }
    end

    def prefill_with_fc_information?(type_de_champ)
      type_de_champ.date? && type_de_champ.prefill_with_france_connect_information?
    end

    def properties_component_from(type_de_champ, errors: '')
      TypesDeChampEditor::PropertiesComponent.new(type_de_champ:, errors:)
    end

    # the menu lists the numbers and the dates as one type each: the first of them
    def type_de_champ_create_params
      permitted = params
        .required(:type_de_champ)
        .permit(:type_champ, :parent_stable_id, :private, :libelle, :after_stable_id)
      permitted[:type_champ] = resolved_type_champ(permitted[:type_champ], TypeDeChamp.new) if permitted.key?(:type_champ)
      permitted
    end

    def type_de_champ_update_params(type_de_champ)
      permitted = params.required(:type_de_champ).permit(:type_champ,
        :numeric_type_champ,
        :temporal_type_champ,
        :libelle,
        :description,
        :mandatory,
        :pj_limit_formats,
        :pj_auto_purge,
        { pj_format_families: [] },
        :drop_down_options_from_text,
        :drop_down_other,
        :pre_rempli_hidden,
        :drop_down_secondary_libelle,
        :drop_down_secondary_description,
        :drop_down_mode,
        :collapsible_explanation_enabled,
        :collapsible_explanation_text,
        :positive_number,
        :min_number,
        :max_number,
        :range_number,
        :birthdate,
        :limit_repetitions,
        :min_repetitions,
        :max_repetitions,
        :prefill_with_france_connect_information,
        :date_in_past,
        :range_date,
        :start_date,
        :end_date,
        :character_limit,
        :formatted_mode,
        :numbers_accepted,
        :letters_accepted,
        :special_characters_accepted,
        :min_character_length,
        :max_character_length,
        :expression_reguliere,
        :expression_reguliere_indications,
        :expression_reguliere_exemple_text,
        :expression_reguliere_error_message,
        :nature,
        :procedures_limit,
        dossier_link_procedure_ids: [],
        editable_options: [
          :cadastres,
          :rpg,
          :unesco,
          :arretes_protection,
          :conservatoire_littoral,
          :reserves_chasse_faune_sauvage,
          :reserves_biologiques,
          :reserves_naturelles,
          :natura_2000,
          :zones_humides,
          :znieff,
        ])
      permitted[:type_champ] = resolved_type_champ(permitted[:type_champ], type_de_champ) if permitted.key?(:type_champ)
      permitted
    end

    def resolved_type_champ(type_champ, type_de_champ)
      case type_champ
      when TypeDeChamp::NUMERIC_MENU_VALUE then resolved_numeric_type_champ(type_de_champ)
      when TypeDeChamp::TEMPORAL_MENU_VALUE then resolved_temporal_type_champ(type_de_champ)
      else
        type_champ
      end
    end

    def resolved_numeric_type_champ(type_de_champ)
      toggle_type_champ = params.dig(:type_de_champ, :numeric_type_champ)
      already_numeric = type_de_champ.is_a?(TypesDeChamp::NumericTypeDeChamp)
      toggle_locked = already_numeric && toggle_type_champ.nil?

      return type_de_champ.type_champ if toggle_locked
      return toggle_type_champ if TypeDeChamp.numeric_type_champ?(toggle_type_champ)

      'integer_number'
    end

    def resolved_temporal_type_champ(type_de_champ)
      toggle_type_champ = params.dig(:type_de_champ, :temporal_type_champ)
      already_temporal = type_de_champ.is_a?(TypesDeChamp::TemporalTypeDeChamp)
      toggle_locked = already_temporal && toggle_type_champ.nil?

      return type_de_champ.type_champ if toggle_locked
      return 'date' if params.dig(:type_de_champ, :birthdate) == '1'
      return toggle_type_champ if TypeDeChamp.temporal_type_champ?(toggle_type_champ)

      'date'
    end

    def draft
      @procedure.draft_revision
    end

    def referentiel_file
      params["referentiel_file"]
    end
  end
end
