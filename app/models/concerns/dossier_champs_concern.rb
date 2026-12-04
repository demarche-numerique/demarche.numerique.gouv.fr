# frozen_string_literal: true

module DossierChampsConcern
  extend ActiveSupport::Concern

  # A stable_id that is not (or no longer) in the dossier's revision. Publishing a
  # revision that removes a champ rebases every non-terminated dossier, so a browser
  # still showing the previous form keeps posting a champ that has since disappeared.
  # It is also raised for a stable_id taken straight from a URL that never matched
  # anything, and for a champ of a row the dossier does not have (or no longer has).
  # Callers that can render turbo_stream drop the orphaned input; see
  # ApplicationController#champ_not_in_revision.
  class ChampNotInRevisionError < StandardError
    attr_reader :public_id

    def initialize(public_id)
      @public_id = public_id.to_s
      super("Champ #{@public_id} is not in the dossier revision")
    end
  end

  # What a type change resets on the champ data: its value, and the
  # établissement it destroys. updated_at is the time of the change.
  # external_state too: a champ left "fetched" with nil data crashes the
  # components rendering the fetched external data.
  RESET_ON_TYPE_CHANGE = %w[
    id type updated_at
    value value_json external_id data external_state fetch_external_data_exceptions
    etablissement_id
  ].freeze

  # The champs laid out as the types de champ of the revision are, until the
  # champs change (reset_champs_cache): the same champ whoever asks.
  def champ_layout
    @champ_layout ||= ChampLayout.lay_out(self)
  end

  # public_champs and private_champs hold the top of the form, the rest being
  # within the header sections (HeaderSectionChamp#children) and the rows of
  # the repetitions (RepetitionChamp#rows). Root as in not within a repetition.
  delegate :public_champs, :private_champs,
    :public_flat_champs, :private_flat_champs,
    :public_root_champs, :private_root_champs,
    :champs, :champs_for_row,
    to: :champ_layout

  # A champ of the form as it is laid out: of the revision, and of a row the dossier has.
  def champ(public_id)
    champ_layout.champ(public_id) || raise(ChampNotInRevisionError.new(public_id))
  end

  def find_type_de_champ_by_stable_id(stable_id, scope = nil)
    type_de_champ = revision.type_de_champ(stable_id)

    case scope
    when :public
      type_de_champ if type_de_champ&.public?
    when :private
      type_de_champ if type_de_champ&.private?
    else
      type_de_champ
    end
  end

  # A public_id designates a champ: its stable_id, followed by its row_id inside a repetition.
  def find_type_de_champ_by_public_id!(public_id, scope = nil)
    stable_id, row_id = public_id.to_s.split('-', 2)
    type_de_champ = find_type_de_champ_by_stable_id(stable_id, scope) || raise(ChampNotInRevisionError.new(public_id))
    [type_de_champ, row_id]
  end

  def champs_for_prefill(stable_ids)
    repetitions, type_de_champs = revision
      .type_de_champs
      .filter { _1.stable_id.in?(stable_ids) }
      .reject(&:in_repetition?)
      .partition(&:repetition?)

    # repetitions first: each champ_for_update resets the layout they are read from
    repetitions.map { champ(it.public_id(nil)) } + type_de_champs.map { champ_for_update(it, updated_by: nil) }
  end

  # tags name the champs outside repetitions of the dossier revision
  def champ_value_for_tag(type_de_champ, path = :value)
    champ = champ(type_de_champ.public_id(nil))
    type_de_champ.champ_value_for_tag(champ.visible? ? champ : nil, path)
  end

  def champ_for_update(type_de_champ, row_id: nil, updated_by:)
    champ = champ_upsert_by!(type_de_champ, row_id)
    champ.updated_by = updated_by
    champ
  end

  def public_champ(public_id)
    champ(public_id).tap { raise ChampNotInRevisionError.new(public_id) if !it.public? }
  end

  def private_champ(public_id)
    champ(public_id).tap { raise ChampNotInRevisionError.new(public_id) if !it.private? }
  end

  def public_champ_for_update(public_id, updated_by:)
    type_de_champ, row_id = find_type_de_champ_by_public_id!(public_id, :public)
    champ_for_update(type_de_champ, row_id:, updated_by:)
  end

  def private_champ_for_update(public_id, updated_by:)
    type_de_champ, row_id = find_type_de_champ_by_public_id!(public_id, :private)
    champ_for_update(type_de_champ, row_id:, updated_by:)
  end

  def repetition_add_row(type_de_champ, updated_by:, prefilled_by: nil)
    raise "Can't add row to non-repetition type de champ" if !type_de_champ.repetition?

    row_id = ULID.generate
    marker = champ_for_update(type_de_champ, row_id:, updated_by:)
    marker.mark_prefilled_by!(prefilled_by) if prefilled_by
    row_id
  end

  def repetition_remove_row(type_de_champ, row_id, updated_by:)
    raise "Can't remove row from non-repetition type de champ" if !type_de_champ.repetition?

    champ = champ_for_update(type_de_champ, row_id:, updated_by:)
    champ.discard!
  end

  def stable_id_in_revision?(stable_id)
    revision_stable_ids.member?(stable_id.to_i)
  end

  def reload(...)
    super.tap { reset_champs_cache }
  end

  def merge_user_buffer_stream!
    merge_buffer_champ_data(Dossier::USER_BUFFER_STREAM)
  end

  def merge_instructeur_buffer_stream!
    merge_buffer_champ_data(Dossier::INSTRUCTEUR_BUFFER_STREAM)
  end

  def reset_user_buffer_stream!
    destroy_champ_data_on_stream(Dossier::USER_BUFFER_STREAM)
  end

  def reset_instructeur_buffer_stream!
    destroy_champ_data_on_stream(Dossier::INSTRUCTEUR_BUFFER_STREAM)
  end

  # Sans édition instructeur sur ces démarches, le buffer ne porte que des propositions de
  # référentiel : leurs cibles, lignes de répétition comprises, suffisent à les reconnaître.
  def discard_instructeur_buffer_proposal!(type_de_champs)
    target_stable_ids = type_de_champs.map(&:stable_id)
    repetition_stable_ids = type_de_champs.filter_map { it.enclosing_repetition&.stable_id }
    buffer = champ_data.filter(&:instructeur_buffer_stream?)
    row_ids = buffer.filter { it.row? && it.stable_id.in?(repetition_stable_ids) }.map(&:row_id)
    discarded = buffer.filter { it.stable_id.in?(target_stable_ids) || it.row_id.in?(row_ids) }
    return if discarded.empty?

    champ_data.destroy(*discarded)
    reset_champs_cache
  end

  def user_buffer_changes?
    champ_data_on_user_buffer_stream.present?
  end

  def instructeur_buffer_changes?
    champ_data_on_instructeur_buffer_stream.present?
  end

  def history
    champ_data.filter(&:history_stream?)
  end

  def set_default_value_for_france_connect_champs(user_email)
    revision.public_root_type_de_champs.filter(&:france_connect?).each do |type_de_champ|
      existing_champ_data_on_main_stream = champ_data_on_main_stream.any? { _1.stable_id == type_de_champ.stable_id }

      next if existing_champ_data_on_main_stream && en_construction?

      champ = champ_for_update(type_de_champ, updated_by: user_email)

      champ.fetch_later! if champ.may_fetch_later?
    end
  end

  def user_changed_columns
    changed_columns_for(champ_data_on_user_buffer_stream)
  end

  def instructeur_changed_columns
    changed_columns_for(champ_data_on_instructeur_buffer_stream)
  end

  private

  # The reference champs are the main stream counterparts of the buffer champs,
  # plus the champs of the rows the buffer removes (they only exist on main).
  def changed_columns_for(buffer_champs)
    return [] if buffer_champs.blank?

    public_ids = buffer_champs.map(&:public_id).to_set
    discarded_row_ids = buffer_champs.filter { _1.row? && _1.discarded? }.map(&:row_id).to_set
    reference_champs = champ_data_on_main_stream.filter { _1.public_id.in?(public_ids) || _1.row_id.in?(discarded_row_ids) }

    ChangedColumn.columns(revision, buffer_champs.index_by(&:public_id), reference_champs.index_by(&:public_id))
  end

  def changed_champ_data_ids_for_merge(stream)
    stream_h = champ_data.where(stream:, stable_id: revision_stable_ids)
      .pluck(:stable_id, :row_id, :id)
      .to_h { |(stable_id, row_id, id)| [TypeDeChamp.public_id(stable_id, row_id), id] }

    return [[], []] if stream_h.empty?

    main_h = champ_data.where(stream: Dossier::MAIN_STREAM, stable_id: revision_stable_ids)
      .pluck(:stable_id, :row_id, :id)
      .to_h { |(stable_id, row_id, id)| [TypeDeChamp.public_id(stable_id, row_id), id] }

    main_public_ids = main_h.keys
    stream_public_ids = stream_h.keys

    changed_ids = main_public_ids.intersection(stream_public_ids).map { main_h[it] }
    stream_ids = stream_h.values

    # mark champ_data in discarded rows as changed
    discarded_row_ids = champ_data.where(stream:, stable_id: revision_stable_ids)
      .where.not(row_id: nil)
      .where.not(discarded_at: nil)
      .pluck(:row_id)

    if discarded_row_ids.present?
      changed_ids += champ_data.where(stream: Dossier::MAIN_STREAM, row_id: discarded_row_ids).pluck(:id)
    end

    [stream_ids, changed_ids]
  end

  def merge_buffer_champ_data(stream)
    now = Time.zone.now
    history_stream = "#{Dossier::HISTORY_STREAM}#{now}"

    buffer_champ_data = transaction do
      # a concurrent merge of this buffer waits here, then finds it merged
      Dossier.where(id:).lock.pick(:id)

      buffer_ids, changed_ids = changed_champ_data_ids_for_merge(stream)
      next if buffer_ids.empty?

      # if merging user buffer, discard any instructeur made changes
      discard_instructeur_buffer_conflicts(buffer_ids) if stream == Dossier::USER_BUFFER_STREAM

      # "main" to "history" first: a buffer row cannot reach "main" while its counterpart is there
      move_champ_data(changed_ids, from: Dossier::MAIN_STREAM, stream: history_stream)
      move_champ_data(buffer_ids, from: stream, stream: Dossier::MAIN_STREAM, updated_at: now, value_updated_at: now, checkpoint: history_stream)

      buffer_ids = buffer_ids.to_set
      champ_data.filter { buffer_ids.member?(it.id) }.tap { update_champs_timestamps(it, stream) }
    end
    return if buffer_champ_data.nil?

    reset_champs_cache

    with_main_stream do
      prefill_and_enqueue_fetch_external_data_jobs(buffer_champ_data.filter(&:referentiel?), revision.private_flat_type_de_champs)
    end

    history_stream
  end

  def discard_instructeur_buffer_conflicts(buffer_ids)
    stable_and_row_ids = champ_data.where(id: buffer_ids).pluck(:stable_id, :row_id)
    conflicting = stable_and_row_ids.to_set

    destroy_champ_data(champ_data.where(stream: Dossier::INSTRUCTEUR_BUFFER_STREAM).where([:stable_id, :row_id] => stable_and_row_ids)) do
      it.instructeur_buffer_stream? && conflicting.include?([it.stable_id, it.row_id])
    end
  end

  # Through the loaded instances, written with their rows and left without
  # changes for an autosave to write again; then the rows written since the load.
  # No callbacks and no timestamps, unless given.
  def move_champ_data(ids, from:, **attributes)
    ids = ids.to_set
    loaded = champ_data.filter { ids.member?(it.id) }
    loaded.each { it.update_columns(attributes) }

    unloaded_ids = ids - loaded.map(&:id)
    champ_data.where(id: unloaded_ids.to_a, stream: from).update_all(attributes) if unloaded_ids.any?
  end

  def destroy_champ_data_on_stream(stream)
    destroy_champ_data(champ_data.where(stream:)) { it.stream == stream }
    reset_champs_cache
  end

  # The loaded champ data the block selects go through the association, which
  # drops them from its target with their rows; the rows of the scope written
  # since the load were never loaded.
  def destroy_champ_data(scope, &selected)
    loaded = champ_data.filter(&selected)
    champ_data.destroy(*loaded)
    scope.where.not(id: loaded.map(&:id)).destroy_all
  end

  def revision_stable_ids
    @revision_stable_ids ||= revision.type_de_champs.map(&:stable_id).to_set
  end

  def champ_data_in_revision
    champ_data.filter { stable_id_in_revision?(_1.stable_id) }
  end

  def champ_data_on_main_stream
    champ_data_in_revision.filter(&:main_stream?)
  end

  def champ_data_on_user_buffer_stream
    champ_data_in_revision.filter(&:user_buffer_stream?)
  end

  def champ_data_on_instructeur_buffer_stream
    champ_data_in_revision.filter(&:instructeur_buffer_stream?)
  end

  def champ_upsert_by!(type_de_champ, row_id)
    check_valid_stream_on_write?(type_de_champ)
    check_valid_row_id_on_write?(type_de_champ, row_id)

    # Memory-first lookup: champ_data is (almost) always loaded here, and going
    # through create_or_find_by for an existing champ costs a savepoint plus an
    # insert/conflict roundtrip per call.
    data = champ_data.find { _1.stream == stream && _1.public_id == type_de_champ.public_id(row_id) }

    if data.nil?
      data = create_champ_data!(type_de_champ, row_id)

      if !main_stream? && data.previously_new_record?
        main_stream_data = champ_data.find_by(stable_id: type_de_champ.stable_id, row_id:, stream: Dossier::MAIN_STREAM)
        data.clone_value_from(main_stream_data) if main_stream_data.present?
      end
    end

    data = recreate_champ_data!(data, type_de_champ) if data.class != type_de_champ.champ_class

    # If the dossier instance on the champ data has changed we need to update the association cache
    if data.dossier.object_id != object_id
      data.association(:dossier).target = self
    end

    reset_champs_cache

    data.save!
    data.type_de_champ = type_de_champ
    data
  end

  def create_champ_data!(type_de_champ, row_id, **attributes)
    data = Dossier.no_touching do
      champ_data
        .create_with(**type_de_champ.params_for_champ, source_stream: stream, **attributes)
        .create_or_find_by!(stable_id: type_de_champ.stable_id, row_id:, stream:)
    end
    # found, not created: another request created it since the champ data were loaded
    champ_data << data if !data.previously_new_record?
    data
  end

  # A revision changed the type of the champ: what it held means nothing to the
  # new type, the rest of the row carries over. The champ data of another class
  # is a record of its own, which goes with its attachments and geo areas.
  def recreate_champ_data!(data, type_de_champ)
    attributes = data.attributes.except(*RESET_ON_TYPE_CHANGE).merge("value_updated_at" => data.value_updated_at)
    Dossier.no_touching { champ_data.destroy(data) }
    create_champ_data!(type_de_champ, data.row_id, **attributes.symbolize_keys)
  end

  def check_valid_stream_on_write?(type_de_champ)
    if type_de_champ.private?
      if !main_stream?
        raise "Can not write a private champ to \"#{stream}\" stream"
      end
    elsif main_stream? && en_construction?
      raise 'Can not write to "main" stream on a dossier "en construction"'
    end
  end

  def check_valid_row_id_on_write?(type_de_champ, row_id)
    if type_de_champ.repetition?
      if row_id.blank?
        raise "type_de_champ #{type_de_champ.stable_id} in revision #{revision_id} must have a row_id because it represents a row in a repetition"
      end
    else
      check_valid_row_id_on_read?(type_de_champ, row_id)
      # a row removed since the page was rendered (an upload finishing after it)
      raise ChampNotInRevisionError.new(type_de_champ.public_id(row_id)) if !live_row?(type_de_champ, row_id)
    end
  end

  # a champ outside any repetition always is
  def live_row?(type_de_champ, row_id)
    repetition = type_de_champ.enclosing_repetition
    return true if repetition.nil?

    champ = champ_layout.champ(repetition.public_id(nil))
    champ&.repetition? && champ.row_ids.include?(row_id)
  end

  def check_valid_row_id_on_read?(type_de_champ, row_id)
    if revision.type_de_champ(type_de_champ.stable_id)&.in_repetition?
      if row_id.blank?
        raise "type_de_champ #{type_de_champ.stable_id} in revision #{revision_id} must have a row_id because it is part of a repetition"
      end
    elsif row_id.present? && stable_id_in_revision?(type_de_champ.stable_id)
      raise "type_de_champ #{type_de_champ.stable_id} in revision #{revision_id} can not have a row_id because it is not part of a repetition"
    end
  end

  def reset_champs_cache
    @champ_layout = nil
    @revision_stable_ids = nil
  end
end
