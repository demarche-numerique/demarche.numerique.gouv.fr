# frozen_string_literal: true

class Cron::DossierOperationLogMoveToColdStorageJob < Cron::CronJob
  self.schedule_expression = "every day at 23:00"

  BATCH_SIZE = 100
  INTERVAL = 10.seconds

  def perform
    ids = DossierOperationLog.with_data.order(:id).ids

    ids.each_slice(BATCH_SIZE).with_index do |batch, index|
      DossierOperationLogMoveToColdStorageBatchJob.set(wait: INTERVAL * index).perform_later(batch)
    end
  end
end
