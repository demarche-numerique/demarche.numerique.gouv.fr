# frozen_string_literal: true

describe DossierWebhookEventsConcern do
  let(:procedure) { procedures.individual }
  let(:dossier) { dossiers.en_construction }
  let(:webhook) { webhooks.default }

  before { webhook.debounce_delivery_flag.remove }

  def emit(event_type = :application_submitted)
    dossier.emit_webhook_event(event_type)
  end

  it 'creates an event and enqueues a delivery for subscribed webhooks' do
    webhook

    expect { emit }.to change { procedure.webhook_events.count }.by(1)
      .and have_enqueued_job(Webhooks::DeliveryJob).with(webhook.id)

    event = procedure.webhook_events.last
    expect(event.dossier_id).to eq(dossier.id)
    expect(event.event_type).to eq("application_submitted")
  end

  it 'schedules a single delivery for a burst of events' do
    expect { 3.times { emit } }.to change { procedure.webhook_events.count }.by(3)

    expect(Webhooks::DeliveryJob).to have_been_enqueued.with(webhook.id).once
  end

  it 'keeps emitting for existing webhooks once the feature is disabled' do
    Flipper.disable(:webhooks_api, procedure)

    expect { emit }.to change { procedure.webhook_events.count }.by(1)
      .and have_enqueued_job(Webhooks::DeliveryJob).with(webhook.id)
  end

  it 'does nothing when no webhook is subscribed to the event type' do
    expect { emit(:message_sent) }.not_to change { procedure.webhook_events.count }
  end

  it 'creates the event but no delivery when the webhook is disabled' do
    webhook.update!(enabled: false)

    expect { emit }.to change { procedure.webhook_events.count }.by(1)
    expect(Webhooks::DeliveryJob).not_to have_been_enqueued.with(webhook.id)
  end

  it 'does nothing for a brouillon' do
    webhooks.default.update!(event_types: ["message_sent"])

    expect { dossiers.brouillon.emit_webhook_event(:message_sent) }
      .not_to change { procedure.webhook_events.count }
  end

  it 'does nothing when the procedure has been discarded' do
    webhook
    allow(dossier).to receive(:procedure).and_return(nil)

    expect { emit }.not_to change { procedure.webhook_events.count }
  end

  it 'reports and swallows unexpected errors' do
    webhook
    allow(WebhookEvent).to receive(:create!).and_raise("boom")
    expect(Sentry).to receive(:capture_exception)
      .with(an_instance_of(RuntimeError), tags: { procedure: procedure.id, dossier: dossier.id }, extra: { event_type: :application_submitted })

    expect { emit }.not_to raise_error
  end
end
