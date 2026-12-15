# frozen_string_literal: true

# The champs of a dossier on its stream, laid out as the types de champ of its
# revision are (Dossier#champ_layout), from the champ data on that stream. A
# champ data instance is shared by every stream the dossier switches to, so a
# champ holds no place of its own: it finds it here by public id. The rows are
# built here, and hold their children. The champ data is kept as stored, the
# main stream data outside the revision included (exports).
class ChampLayout < Data.define(
  :public_champs, :private_champs,
  :public_flat_champs, :private_flat_champs,
  :public_root_champs, :private_root_champs,
  :champs_by_public_id, :champs_by_row_id,
  :ancestors_by_public_id, :children_by_public_id, :rows_by_stable_id, :row_by_public_id,
  :stored_champ_data_by_public_id
)
  class NotLaidOutError < StandardError
    def initialize(champ)
      super("champ #{champ.public_id} was not laid out: get it from its dossier")
    end
  end

  def self.lay_out(dossier) = Builder.new(dossier).build

  # A write resets the layout: the rows are read off their markers, nothing
  # is projected.
  def self.live_row?(dossier, repetition, row_id) = Builder.new(dossier).live_row?(repetition.stable_id, row_id)

  # All champs in document order, the content of header sections and rows
  # inlined after them.
  def champs = public_flat_champs + private_flat_champs

  # nil for a champ that is not laid out: not of the revision, or of a row the dossier has not
  def champ(public_id) = champs_by_public_id[public_id.to_s]

  # The champ data stored under a public id, of the revision or outside it,
  # whatever its type: what the columns of every revision read.
  def stored_champ_data(public_id) = stored_champ_data_by_public_id[public_id.to_s]

  # what a champ on `row_id` can reference: its own row, and what sits outside
  # repetitions; a champ outside any repetition sees only the latter
  def champs_for_row(row_id)
    return champs_by_row_id.fetch(nil, []) if row_id.nil?

    champs_by_row_id.fetch(row_id, []) + champs_by_row_id.fetch(nil, [])
  end

  def ancestors(champ) = fetch(ancestors_by_public_id, champ)
  def children(header_section) = fetch(children_by_public_id, header_section)
  # a repetition is never nested: its stable id is enough, and serves its row champs too
  def rows(repetition) = rows_by_stable_id.fetch(repetition.stable_id) { raise NotLaidOutError, repetition }
  def row(champ) = fetch(row_by_public_id, champ)

  private

  def fetch(by_public_id, champ) = by_public_id.fetch(champ.public_id) { raise NotLaidOutError, champ }

  class Builder
    def initialize(dossier)
      @dossier = dossier
      champ_data = champ_data_on_stream
      @champ_data_by_public_id = champ_data.index_by(&:public_id)
      # the live rows of each repetition, as the champs marking them, in row order
      @row_markers_by_stable_id = champ_data
        .filter { it.row? && !it.discarded? }
        .sort_by(&:row_id)
        .group_by(&:stable_id)
      @ancestors = {}
      @children = {}
      @rows = {}
      @row_of = {}
    end

    def live_row?(stable_id, row_id) = @row_markers_by_stable_id.fetch(stable_id, []).any? { it.row_id == row_id }

    def build
      public_flat_champs = []
      private_flat_champs = []
      public_champs = walk(@dossier.revision.public_type_de_champs, ancestors: [], row: nil, flat: public_flat_champs)
      private_champs = walk(@dossier.revision.private_type_de_champs, ancestors: [], row: nil, flat: private_flat_champs)

      ChampLayout.new(
        public_champs:,
        private_champs:,
        public_flat_champs: public_flat_champs.freeze,
        private_flat_champs: private_flat_champs.freeze,
        public_root_champs: public_flat_champs.reject(&:in_repetition?).freeze,
        private_root_champs: private_flat_champs.reject(&:in_repetition?).freeze,
        champs_by_public_id: (public_flat_champs + private_flat_champs).index_by(&:public_id).freeze,
        champs_by_row_id: (public_flat_champs + private_flat_champs).group_by(&:row_id).freeze,
        ancestors_by_public_id: @ancestors.freeze,
        children_by_public_id: @children.freeze,
        rows_by_stable_id: @rows.freeze,
        row_by_public_id: @row_of.freeze,
        stored_champ_data_by_public_id: @champ_data_by_public_id.freeze
      )
    end

    private

    # The champ data on the stream of the dossier, over all its main stream
    # data: the fields of other revisions included, never laid out.
    def champ_data_on_stream
      main = @dossier.champ_data.filter(&:main_stream?)

      if @dossier.user_buffer_stream?
        (buffer_champ_data(:user_buffer_stream?) + main).uniq(&:public_id)
      elsif @dossier.instructeur_buffer_stream?
        (buffer_champ_data(:instructeur_buffer_stream?) + main).uniq(&:public_id)
      elsif @dossier.user_history_stream?
        @dossier.champ_data
          # only "main" and "history"
          .reject(&:buffer_stream?)
          # only updates made before last submission
          .filter { it.value_updated_at <= @dossier.en_construction_at }
          # take last change
          .sort_by(&:value_updated_at).reverse
          # compact
          .uniq(&:public_id)
      else
        main
      end
    end

    # a buffer row outside the revision is left behind, not laid over main
    def buffer_champ_data(stream)
      @dossier.champ_data.filter { it.public_send(stream) && @dossier.stable_id_in_revision?(it.stable_id) }
    end

    def walk(type_de_champs, ancestors:, row:, flat:)
      type_de_champs.map do |type_de_champ|
        champ = project_champ(type_de_champ, row_id: row&.id)
        @ancestors[champ.public_id] = ancestors
        @row_of[champ.public_id] = row
        flat << champ

        if type_de_champ.header_section?
          @children[champ.public_id] = walk(type_de_champ.children, ancestors: [*ancestors, champ].freeze, row:, flat:)
        elsif type_de_champ.repetition?
          @rows[champ.stable_id] = lay_out_rows(champ, ancestors: [*ancestors, champ].freeze, flat:)
        end

        champ
      end.freeze
    end

    def lay_out_rows(repetition, ancestors:, flat:)
      @row_markers_by_stable_id.fetch(repetition.stable_id, []).map.with_index(1) do |marker, index|
        row = RepetitionRow.new(id: marker.row_id, index:, repetition:, prefilled_by: marker.prefilled_by)
        row.lay_out(children: walk(repetition.type_de_champ.children, ancestors:, row:, flat:))
      end.freeze
    end

    # A stored champ is the instance the dossier loaded, one that is not is
    # built. Either way its dossier is this one, on this stream: champ_data has
    # no inverse, and would load another.
    def project_champ(type_de_champ, row_id:)
      data = @champ_data_by_public_id[type_de_champ.public_id(row_id)]
      if data.nil? || !data.is_type?(type_de_champ.type_champ)
        value = type_de_champ.champ_blank?(data) ? nil : data.value
        updated_at = data&.value_updated_at || @dossier.depose_at || @dossier.created_at
        rebased_at = data&.rebased_at
        type_de_champ.build_champ(dossier: @dossier, row_id:, updated_at:, rebased_at:, value:, stream: @dossier.stream)
      else
        data.association(:dossier).target = @dossier
        data.type_de_champ = type_de_champ
        data
      end
    end
  end
end
