# frozen_string_literal: true

describe SentryTraces do
  describe 'traces sampler' do
    def sample_rate(sampling_context) = Sentry.configuration.traces_sampler.call(sampling_context)
    def rate_of(method, path) = sample_rate({ env: { 'REQUEST_METHOD' => method, 'PATH_INFO' => path } })

    it 'samples the busiest entry points less than the others' do
      expect([
        rate_of('POST', '/api/v2/graphql'),
        rate_of('PATCH', '/dossiers/42/brouillon'),
        rate_of('GET', '/ping'),
        rate_of('GET', '/dossiers/42/messagerie'),
        rate_of('POST', '/dossiers/42/commentaire'),
        sample_rate({ transaction_context: { op: 'queue.sidekiq-cron' } }),
      ]).to eq([0.002, 0.002, 0, 0.001, 0.005, 0.005])
    end

    it 'follows the decision of the trace it continues' do
      expect(sample_rate({ parent_sampled: true, env: { 'REQUEST_METHOD' => 'GET', 'PATH_INFO' => '/ping' } })).to be(true)
    end
  end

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
