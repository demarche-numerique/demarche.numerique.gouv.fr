# frozen_string_literal: true

describe 'Webhook events emission', type: :model do
  let(:procedure) { procedures.individual }
  let(:webhook) { webhooks.default }
  let(:instructeur) { instructeurs.default }

  before { webhook.update!(event_types: Webhook::EVENT_TYPES) }

  def events_for(dossier, event_type)
    procedure.webhook_events.where(dossier_id: dossier.id, event_type:)
  end

  it 'raises at the emit site on an event type missing from EVENT_TYPES' do
    expect { dossiers.en_construction.emit_webhook_event(:dossier_acepte) }
      .to raise_error(ArgumentError, /dossier_acepte/)
  end

  it 'emits on dossier state transitions' do
    dossier = dossiers.en_construction

    expect { dossier.passer_en_instruction!(instructeur:) }
      .to change { events_for(dossier, "application_review_started").count }.by(1)

    expect { dossier.accepter!(instructeur:, motivation: "ok") }
      .to change { events_for(dossier, "application_approved").count }.by(1)

    expect { dossier.repasser_en_instruction!(instructeur:) }
      .to change { events_for(dossier, "application_review_reopened").count }.by(1)
  end

  it 'emits when the dossier is hidden from administration' do
    dossier = dossiers.refuse

    expect { dossier.hide_and_keep_track!(instructeur, :instructeur_request) }
      .to change { events_for(dossier, "application_deleted").count }.by(1)
  end

  it 'emits on new commentaire, but not on system commentaires' do
    dossier = dossiers.en_construction

    expect { CommentaireService.create!(instructeur, dossier, body: "Bonjour") }
      .to change { events_for(dossier, "message_sent").count }.by(1)

    expect { CommentaireService.create!(CONTACT_EMAIL, dossier, body: "system") }
      .not_to change { events_for(dossier, "message_sent").count }
  end

  it 'emits opinion_submitted when an avis receives its answer, not on later edits' do
    dossier = dossiers.en_instruction

    expect { avis.pending.submit_answer(answer: "Avis favorable.") }
      .to change { events_for(dossier, "opinion_submitted").count }.by(1)

    expect { avis.pending.submit_answer(answer: "Avis favorable, complété.") }
      .not_to change { events_for(dossier, "opinion_submitted").count }
  end

  it 'refuses a blank answer, keeping the opinion_submitted emission for the real one' do
    dossier = dossiers.en_instruction
    pending_avis = avis.pending

    expect { expect(pending_avis.submit_answer(answer: "")).to be(false) }
      .not_to change { events_for(dossier, "opinion_submitted").count }
    expect(pending_avis.errors).to be_of_kind(:answer, :blank)
    expect(pending_avis.reload.answer).to be_nil

    expect { pending_avis.submit_answer(answer: "Avis favorable.") }
      .to change { events_for(dossier, "opinion_submitted").count }.by(1)
  end

  it 'emits on label changes, once even when repeated' do
    dossier = dossiers.en_construction
    label = procedure.labels.create!(name: "À relancer", color: "green_emeraude")

    expect { 2.times { dossier.add_label(label) } }
      .to change { events_for(dossier, "label_added").count }.by(1)

    expect { dossier.remove_label(label) }
      .to change { events_for(dossier, "label_removed").count }.by(1)

    expect { dossier.remove_label(label) }
      .not_to change { events_for(dossier, "label_removed").count }
  end

  it 'emits when a groupe instructeur is reassigned' do
    dossier = dossiers.en_construction
    other_groupe = procedure.groupe_instructeurs.create!(label: "Autre groupe")

    expect { dossier.assign_to_groupe_instructeur(other_groupe, DossierAssignment.modes.fetch(:manual), instructeur) }
      .to change { events_for(dossier, "application_review_group_changed").count }.by(1)
  end

  it 'emits application_updated before the application_review_group_changed a re-routing triggers' do
    dossier = dossiers.en_construction
    other_groupe = procedure.groupe_instructeurs.create!(label: "Autre groupe")
    allow(RoutingEngine).to receive(:compute) do |routed|
      routed.assign_to_groupe_instructeur(other_groupe, DossierAssignment.modes.fetch(:auto))
    end

    dossier.usager_submit_en_construction!

    expect(procedure.webhook_events.where(dossier_id: dossier.id).order(:id).pluck(:event_type))
      .to eq(["application_updated", "application_review_group_changed"])
  end

  it 'emits application_updated when an instructeur submits changes to the public champs' do
    dossier = dossiers.en_construction
    other_groupe = procedure.groupe_instructeurs.create!(label: "Autre groupe")
    allow(RoutingEngine).to receive(:compute) do |routed|
      routed.assign_to_groupe_instructeur(other_groupe, DossierAssignment.modes.fetch(:auto))
    end

    dossier.instructeur_submit_en_construction!(instructeur:, notify: false)

    expect(procedure.webhook_events.where(dossier_id: dossier.id).order(:id).pluck(:event_type))
      .to eq(["application_updated", "application_review_group_changed"])
  end

  it 'emits application_submitted before the application_review_group_changed a routing at deposit triggers' do
    dossier = dossiers.brouillon
    other_groupe = procedure.groupe_instructeurs.create!(label: "Autre groupe")
    allow(RoutingEngine).to receive(:compute) do |routed|
      routed.assign_to_groupe_instructeur(other_groupe, DossierAssignment.modes.fetch(:auto))
    end

    dossier.passer_en_construction!

    expect(procedure.webhook_events.where(dossier_id: dossier.id).order(:id).pluck(:event_type))
      .to eq(["application_submitted", "application_review_group_changed"])
  end

  it 'does not emit application_deleted when a brouillon is hidden' do
    dossier = dossiers.brouillon

    expect { dossier.hide_and_keep_track!(dossier.user, :user_request) }
      .not_to change { events_for(dossier, "application_deleted").count }
  end

  it 'emits application_deleted only once when the dossier is hidden twice' do
    dossier = dossiers.refuse
    dossier.hide_and_keep_track!(instructeur, :instructeur_request)

    expect { dossier.hide_and_keep_track!(dossier.user, :user_request) }
      .not_to change { events_for(dossier, "application_deleted").count }
  end

  it 'emits application_restored when a hidden dossier is restored' do
    dossier = dossiers.refuse
    dossier.hide_and_keep_track!(instructeur, :instructeur_request)

    expect { dossier.restore(instructeur) }
      .to change { events_for(dossier, "application_restored").count }.by(1)
  end

  it 'emits application_restored before the application_review_started a restore on an auto-archived procedure triggers' do
    dossier = dossiers.en_construction
    dossier.hide_and_keep_track!(dossier.user, :user_request)
    procedure.update_column(:auto_archive_on, 1.day.ago)

    dossier.restore(dossier.user)

    expect(events_for(dossier, ["application_restored", "application_review_started"]).order(:id).pluck(:event_type))
      .to eq(["application_restored", "application_review_started"])
  end

  it 'emits application_updated when the usager corrects their identity' do
    dossier = dossiers.en_construction

    expect { dossier.usager_update_identity_en_construction! }
      .to change { events_for(dossier, "application_updated").count }.by(1)
  end

  it 'emits application_restored when an expired-hidden dossier is restored' do
    dossier = dossiers.refuse
    dossier.hide_and_keep_track!(:automatic, :expired)

    expect { dossier.extend_conservation_and_restore(1.month, instructeur) }
      .to change { events_for(dossier, "application_restored").count }.by(1)
    expect(dossier.reload.hidden_by_expired_at).to be_nil
    expect(dossier.hidden_by_reason).to be_nil
  end

  it 'emits application_restored when a new conservation period brings back an expired-hidden dossier' do
    dossier = dossiers.refuse
    dossier.update!(termine_close_to_expiration_notice_sent_at: 3.weeks.ago)
    dossier.hide_and_keep_track!(:automatic, :expired)

    expect { ResetExpiringDossiersJob.perform_now(procedure) }
      .to change { events_for(dossier, "application_restored").count }.by(1)
  end

  it 'leaves an expired-hidden dossier hidden when its extension fails validation' do
    dossier = dossiers.refuse
    dossier.hide_and_keep_track!(:automatic, :expired)
    allow(dossier).to receive(:valid?).and_return(false)

    expect { dossier.extend_conservation_and_restore(1.month, instructeur) }
      .not_to change { events_for(dossier, "application_restored").count }
    expect(dossier.reload.hidden_by_expired_at).to be_present
  end

  describe 'procedure removal' do
    it 'emits nothing on removal nor on restore, leaving the webhooks untouched' do
      dossier = dossiers.en_construction
      administrateur = procedure.administrateurs.first

      expect { procedure.discard_and_keep_track!(administrateur) }
        .not_to change { procedure.webhook_events.count }

      expect(webhook.reload.enabled).to be(true)
      expect(dossier.reload.hidden_by_administration_at).to be_present
      expect(procedure.reload).to be_discarded

      expect { procedure.restore(administrateur) }
        .not_to change { procedure.webhook_events.count }

      expect(procedure.reload).to be_kept
      expect(dossier.reload.hidden_by_administration_at).to be_nil
      expect(webhook.reload.enabled).to be(true)
    end
  end

  it 'emits application_changes_requested after the dossier moved back en construction' do
    dossier = dossiers.en_instruction
    commentaire = CommentaireService.build(instructeur, dossier, body: "Merci de corriger")

    expect { dossier.flag_as_pending_correction!(commentaire) }
      .to change { events_for(dossier, "application_changes_requested").count }.by(1)
    expect(dossier.reload).to be_en_construction

    expect(procedure.webhook_events.where(dossier_id: dossier.id).order(:id).pluck(:event_type))
      .to eq(["message_sent", "application_returned_to_submitted", "application_changes_requested"])
  end

  describe 'ordering on auto-transitions' do
    let(:declarative_procedure) { create(:procedure, :published, :for_individual, declarative_with_state:) }
    let(:dossier) { create(:dossier, :brouillon, :with_individual, procedure: declarative_procedure) }

    before { Webhook.create!(procedure: declarative_procedure, url: "https://webhook.exemple.gouv.fr/hook", event_types: Webhook::EVENT_TYPES) }

    context 'declarative accepte' do
      let(:declarative_with_state) { 'accepte' }

      it 'emits application_submitted before the application_approved it triggers' do
        dossier.passer_en_construction!

        expect(declarative_procedure.webhook_events.order(:id).pluck(:event_type))
          .to eq(["application_submitted", "application_approved"])
      end
    end

    context 'declarative en instruction' do
      let(:declarative_with_state) { 'en_instruction' }

      it 'emits application_submitted before the application_review_started it triggers' do
        dossier.passer_en_construction!

        expect(declarative_procedure.webhook_events.order(:id).pluck(:event_type))
          .to eq(["application_submitted", "application_review_started"])
      end
    end
  end

  it 'does not fan out label events when the label itself is destroyed' do
    dossier = dossiers.en_construction
    label = procedure.labels.create!(name: "Éphémère", color: "green_emeraude")
    dossier.dossier_labels.create!(label:)

    expect { label.destroy! }
      .not_to change { events_for(dossier, "label_removed").count }
  end
end
