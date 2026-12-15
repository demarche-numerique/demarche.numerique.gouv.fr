# frozen_string_literal: true

require Rails.root.join('db/migrate/20261209120000_swap_champs_primary_key_to_bigint')

describe SwapChampsPrimaryKeyToBigint do
  subject(:migration) { described_class.new }

  before do
    allow(migration).to receive(:sleep)
    allow(migration).to receive(:say)
  end

  def fail_swap_times(count, error)
    calls = 0
    allow(migration).to receive(:execute) { raise error if (calls += 1) <= count }
  end

  it 'replays the swap after losing the race for the lock' do
    fail_swap_times(2, ActiveRecord::LockWaitTimeout)

    migration.up

    expect(migration).to have_received(:execute).exactly(3).times
    expect(migration).to have_received(:sleep).with(described_class::RETRY_DELAY).twice
  end

  it 'replays the swap after a deadlock' do
    fail_swap_times(1, ActiveRecord::Deadlocked)

    migration.up

    expect(migration).to have_received(:execute).twice
  end

  it 'gives up once the attempts are exhausted' do
    fail_swap_times(described_class::MAX_ATTEMPTS, ActiveRecord::LockWaitTimeout)

    expect { migration.up }.to raise_error(ActiveRecord::LockWaitTimeout)
    expect(migration).to have_received(:execute).exactly(described_class::MAX_ATTEMPTS).times
  end

  it 'does not retry an error that is not about locks' do
    allow(migration).to receive(:execute).and_raise(ActiveRecord::StatementInvalid)

    expect { migration.up }.to raise_error(ActiveRecord::StatementInvalid)
    expect(migration).to have_received(:execute).once
  end
end
