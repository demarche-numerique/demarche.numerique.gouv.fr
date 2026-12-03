# frozen_string_literal: true

RSpec.describe Cron::DossierOperationLogMoveToColdStorageJob, type: :job do
  empty_seeds DossierOperationLog

  let_it_be(:logs) { create_list(:dossier_operation_log, 3, data: { operation: "passer_en_instruction" }) }

  before do
    create(:dossier_operation_log, data: nil)
    stub_const("#{described_class}::BATCH_SIZE", 2)
  end

  it "enqueues the logs still holding data in batches, one every 10 seconds" do
    freeze_time do
      described_class.perform_now

      expect(DossierOperationLogMoveToColdStorageBatchJob).to have_been_enqueued.with(logs.first(2).map(&:id)).at(Time.current)
      expect(DossierOperationLogMoveToColdStorageBatchJob).to have_been_enqueued.with([logs.last.id]).at(10.seconds.from_now)
    end
  end
end
