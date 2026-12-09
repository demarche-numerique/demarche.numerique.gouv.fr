# frozen_string_literal: true

describe BatchLabelSelection do
  let(:instructeur) { instructeurs.default }
  let(:procedure) { procedures.individual }
  let(:d1) { dossiers.en_construction }
  let(:d2) { dossiers.en_instruction }
  let(:d3) { dossiers.accepte }
  let!(:urgent) { create(:label, procedure:, name: 'Urgent') }
  let!(:relancer) { create(:label, procedure:, name: 'Relancer') }
  let!(:signer) { create(:label, procedure:, name: 'Signer') }
  let(:shown) { [urgent.id, relancer.id, signer.id] }

  before do
    d1.add_label(urgent)
    d1.add_label(relancer)
    d2.add_label(urgent)
  end

  it 'gives the state of each label over the selection' do
    selection = described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, d2.id])
    expect(selection.dossiers_count).to eq(2)
    expect(selection.state_for(urgent)).to eq(:checked)
    expect(selection.state_for(relancer)).to eq(:mixed)
    expect(selection.state_for(signer)).to eq(:unchecked)
  end

  it 'counts distinct dossiers when an association is duplicated' do
    DossierLabel.create!(dossier: d1, label: relancer)
    selection = described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, d2.id])
    expect(selection.state_for(relancer)).to eq(:mixed)
    expect(selection.changes(checked_label_ids: [relancer.id], untouched_label_ids: [urgent.id], shown_label_ids: shown))
      .to eq(label_ids_to_add: [relancer.id], label_ids_to_remove: [])
  end

  it 'derives what to add and what to remove' do
    selection = described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, d2.id, d3.id])
    expect(selection.changes(checked_label_ids: [signer.id], untouched_label_ids: [], shown_label_ids: shown))
      .to match(label_ids_to_add: [signer.id], label_ids_to_remove: contain_exactly(urgent.id, relancer.id))
  end

  it 'accepts label ids as strings' do
    selection = described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, d2.id, d3.id])
    expect(selection.changes(checked_label_ids: [signer.id.to_s], untouched_label_ids: [], shown_label_ids: shown.map(&:to_s)))
      .to match(label_ids_to_add: [signer.id], label_ids_to_remove: contain_exactly(urgent.id, relancer.id))
    pair = described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, d2.id])
    expect(pair.changes(checked_label_ids: [urgent.id.to_s], untouched_label_ids: [relancer.id.to_s], shown_label_ids: shown.map(&:to_s)))
      .to eq(label_ids_to_add: [], label_ids_to_remove: [])
  end

  it 'changes nothing for an untouched mixed label, an already complete label or an unknown id' do
    selection = described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, d2.id])
    expect(selection.changes(checked_label_ids: [urgent.id, 0], untouched_label_ids: [relancer.id], shown_label_ids: shown))
      .to eq(label_ids_to_add: [], label_ids_to_remove: [])
  end

  it 'never removes a label the menu did not show' do
    late = create(:label, procedure:, name: 'Créé après ouverture')
    d1.add_label(late)
    selection = described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, d2.id])
    expect(selection.changes(checked_label_ids: [urgent.id], untouched_label_ids: [relancer.id], shown_label_ids: shown))
      .to eq(label_ids_to_add: [], label_ids_to_remove: [])
  end

  it 'leaves out trashed dossiers and dossiers already in a batch' do
    d2.update!(hidden_by_administration_at: Time.current)
    d3.update!(batch_operation: create(:batch_operation, operation: :follow, instructeur:))
    expect(described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, d2.id, d3.id]).dossiers_count).to eq(1)
  end

  context 'with a dossier of another procedure followed by the same instructeur' do
    let(:other_procedure) { create(:procedure, :published, instructeurs: [instructeur]) }
    let(:foreign) { create(:dossier, :en_construction, procedure: other_procedure) }

    it 'leaves it out of the count and of the batch' do
      expect(described_class.new(instructeur:, procedure:, dossier_ids: [d1.id, foreign.id]).dossiers_count).to eq(1)
      batch = described_class.create_batch!(instructeur:, procedure:, dossier_ids: [d1.id, foreign.id], checked_label_ids: [signer.id], untouched_label_ids: [], shown_label_ids: shown)
      expect(batch.dossiers).to contain_exactly(d1)
    end
  end

  describe '.create_batch!' do
    let(:args) { { instructeur:, procedure:, dossier_ids: [d1.id, d2.id], checked_label_ids: [signer.id], untouched_label_ids: [], shown_label_ids: shown } }

    it 'creates the batch on the reserved dossiers' do
      batch = described_class.create_batch!(**args)
      expect(batch.dossiers).to contain_exactly(d1, d2)
      expect(batch.label_ids_to_add).to eq([signer.id])
      expect(batch.label_ids_to_remove).to contain_exactly(urgent.id, relancer.id)
    end

    it 'returns nil when nothing changes' do
      expect(described_class.create_batch!(**args, checked_label_ids: [urgent.id], untouched_label_ids: [relancer.id])).to be_nil
    end

    it 'returns nil once the dossiers are reserved by another batch' do
      described_class.create_batch!(**args)
      expect(described_class.create_batch!(**args)).to be_nil
    end
  end
end

describe BatchLabelSelection, 'concurrent reservation' do
  self.use_transactional_tests = false

  let(:instructeur) { instructeurs.default }
  let(:procedure) { procedures.individual }
  let(:dossier_ids) { [dossiers.en_construction.id, dossiers.en_instruction.id] }
  let(:label_ids) { [] }
  let(:reserving_batch_ids) { [] }

  def lock_waiter_present?
    ActiveRecord::Base.connection.select_value(<<~SQL.squish)
      SELECT 1 FROM pg_stat_activity
      WHERE datname = current_database() AND wait_event_type = 'Lock' AND query ILIKE '%dossiers%' AND pid <> pg_backend_pid()
      LIMIT 1
    SQL
  end

  def wait_for_lock_waiter
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    until lock_waiter_present?
      raise 'no backend is waiting on a lock' if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      Thread.pass
      ActiveRecord::Base.connection.select_value('SELECT pg_sleep(0.05)')
    end
  end

  after do
    @thread_b&.kill
    @thread_b&.join
    DossierLabel.where(label_id: label_ids).delete_all
    Dossier.where(id: dossier_ids).update_all(batch_operation_id: nil)
    DossierBatchOperation.where(dossier_id: dossier_ids).delete_all
    BatchOperation.where(id: reserving_batch_ids).delete_all
    BatchOperation.where(instructeur:, operation: :update_labels).delete_all
    Label.where(id: label_ids).delete_all
  end

  it 'makes a concurrent creation wait for the reservation and then find nothing left' do
    label = Label.create!(procedure:, name: 'Concurrent', color: 'green-bourgeon')
    label_ids << label.id
    reserving = BatchOperation.create!(operation: :follow, instructeur:)
    reserving_batch_ids << reserving.id

    locked = Queue.new
    release = Queue.new

    thread_a = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        Dossier.transaction do
          Dossier.where(id: dossier_ids).order(:id).lock('FOR NO KEY UPDATE').load
          locked << true
          release.pop
          Dossier.where(id: dossier_ids).update_all(batch_operation_id: reserving.id)
        end
      end
    ensure
      locked << true
    end

    begin
      expect(locked.pop).to be(true)
      @thread_b = thread_b = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          described_class.create_batch!(instructeur:, procedure:, dossier_ids:, checked_label_ids: [label.id], untouched_label_ids: [], shown_label_ids: [label.id])
        end
      end

      wait_for_lock_waiter
      expect(thread_b.join(0.2)).to be_nil
    ensure
      release << true
      thread_a.join(5)
    end

    expect(thread_b.join(5)).to be_present
    expect(thread_b.value).to be_nil
    expect(BatchOperation.update_labels.where(instructeur:)).to be_empty
  end
end
