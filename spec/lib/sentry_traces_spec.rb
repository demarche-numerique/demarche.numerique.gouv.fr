# frozen_string_literal: true

describe SentryTraces do
  describe 'wiring' do
    it 'sends only the spans that last 5 ms or more' do
      transaction = Sentry::Transaction.new(name: 'Users::DossiersController#update', op: 'http.server')
      start = transaction.start_timestamp
      transaction.start_child(op: 'db.sql.active_record', start_timestamp: start).finish(end_timestamp: start + 0.001)
      transaction.start_child(op: 'view.process_action.action_controller', start_timestamp: start).finish(end_timestamp: start + 0.05)
      transaction.finish
      transaction_event = Sentry::TransactionEvent.new(configuration: Sentry.configuration, transaction:)

      sent = Sentry.get_current_client.send_event(transaction_event)

      expect(sent.spans.map { it[:op] }).to eq(['view.process_action.action_controller'])
    end
  end
end
