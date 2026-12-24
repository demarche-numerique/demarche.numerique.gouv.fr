# frozen_string_literal: true

describe DossierChampSuggestionsConcern do
  before_all { seed "cases/champ_suggestions" }

  let(:source_procedure) { procedures.suggestions_source }
  let(:target_procedure) { procedures.suggestions_target }
  let(:source) { dossiers.suggestions_source }
  let(:brouillon) { dossiers.suggestions_brouillon }

  before do
    enable_champ_matching(source_procedure, target_procedure)
  end

  def suggest(dossier, type_de_champ, value, **attributes)
    create(:champ_suggestion, dossier:, source_dossier: source, stable_id: type_de_champ.stable_id, type_champ: type_de_champ.type_champ, value:, **attributes)
  end

  def type_de_champ(libelle, dossier: brouillon) = dossier.revision.public_root_type_de_champs.find { it.libelle == libelle }

  describe '#build_champ_suggestions!' do
    subject { brouillon.build_champ_suggestions! }

    it 'builds the suggestions of the usager other dossiers' do
      expect { subject }.to change { brouillon.champ_suggestions.count }.from(0)
    end

    it 'does not insert the values of an owner who lost the dossier while they were selected' do
      allow(brouillon).to receive(:champ_suggestions_to_insert).and_wrap_original do |original|
        original.call.tap { Dossier.where(id: brouillon.id).update_all(user_id: users.instructeur.id) }
      end

      expect { subject }.not_to change { ChampSuggestion.where(dossier: brouillon).count }
    end

    it 'keeps the associations the page preloaded' do
      brouillon.procedure

      subject

      expect(brouillon.association(:procedure)).to be_loaded
    end

    it 'is idempotent' do
      subject
      expect { brouillon.build_champ_suggestions! }.not_to change { brouillon.champ_suggestions.count }
    end

    it 'selects once, even when it finds nothing' do
      allow(brouillon).to receive(:champ_suggestions_to_insert).and_return([])

      subject
      brouillon.reload.build_champ_suggestions!

      expect(brouillon).to have_received(:champ_suggestions_to_insert).once
    end

    it 'leaves the timestamps of the dossier alone' do
      expect { subject }.not_to change { brouillon.reload.attributes.slice('last_champ_updated_at', 'expired_at', 'updated_at') }
    end

    it 'does nothing once the procedure lost the flag (a job enqueued before)' do
      Flipper.disable(:champ_matching, ProcedureFlipperActor.new(target_procedure.id))
      expect { subject }.not_to change { brouillon.champ_suggestions.count }
    end

    it 'does nothing once the dossier is for someone else' do
      brouillon.update_columns(for_tiers: true)
      expect { subject }.not_to change { brouillon.champ_suggestions.count }
    end

    it 'does nothing on a prefilled dossier' do
      brouillon.update_columns(prefilled: true)
      expect { subject }.not_to change { brouillon.champ_suggestions.count }
    end

    it 'does nothing once the dossier is submitted' do
      expect { source.build_champ_suggestions! }.not_to change { source.champ_suggestions.count }
    end
  end

  describe '#finalize_champ_suggestions!' do
    let(:prenom) { type_de_champ('Prénom') }
    let(:email) { type_de_champ('Adresse électronique') }
    let(:phone) { type_de_champ('Téléphone') }
    let(:date) { type_de_champ('Date de naissance') }

    def fill(dossier, type_de_champ, value)
      dossier.champ_for_update(type_de_champ, updated_by: dossier.user.email).update!(value:)
    end

    before do
      suggest(brouillon, prenom, 'Marlène', accepted_at: Time.zone.now)
      suggest(brouillon, email, 'a@exemple.fr', accepted_at: Time.zone.now)
      suggest(brouillon, phone, '0612345678')
      suggest(brouillon, date, '1985-03-12')
      suggest(brouillon, date, '1990-01-01', position: nil, payload: nil, validation_errors: ['not_a_date'])
      fill(brouillon, prenom, 'Marlène')
      fill(brouillon, email, 'b@exemple.fr')
      fill(brouillon, phone, '06 12 34 56 78')
    end

    it 'computes the outcomes and empties the payloads' do
      brouillon.finalize_champ_suggestions!

      outcomes = brouillon.champ_suggestions.where(validation_errors: nil).to_h { [it.stable_id, it.outcome] }
      expect(outcomes).to eq(
        prenom.stable_id => 'accepted_kept',
        email.stable_id => 'accepted_edited',
        phone.stable_id => 'typed_same',
        date.stable_id => 'ignored'
      )
      expect(brouillon.champ_suggestions.pluck(:payload).compact).to be_empty
    end

    it 'counts a champ whose type is no longer comparable as not deposited' do
      ChampData.where(dossier_id: brouillon.id, stable_id: prenom.stable_id).update_all(type: 'Champs::DropDownListChamp')

      brouillon.finalize_champ_suggestions!

      expect(brouillon.champ_suggestions.find_by!(stable_id: prenom.stable_id)).to be_outcome_accepted_edited
      expect(brouillon.champ_suggestions.pluck(:payload).compact).to be_empty
    end

    it 'counts a datetime accepted then moved to another time of the same day as edited' do
      rendez_vous = type_de_champ('Date et heure du rendez-vous')
      suggest(brouillon, rendez_vous, '2025-10-10T08:35:00+02:00', accepted_at: Time.zone.now)
      fill(brouillon, rendez_vous, '2025-10-10T15:52:00+02:00')

      brouillon.finalize_champ_suggestions!

      expect(brouillon.champ_suggestions.find_by!(stable_id: rendez_vous.stable_id)).to be_outcome_accepted_edited
    end

    it 'does not recompute outcomes already set' do
      brouillon.finalize_champ_suggestions!
      fill(brouillon, email, 'a@exemple.fr')

      expect { brouillon.finalize_champ_suggestions! }.not_to change { brouillon.champ_suggestions.order(:id).pluck(:outcome) }
    end
  end

  describe '#purge_champ_suggestions!' do
    it 'deletes the suggestions of the dossier' do
      suggest(brouillon, type_de_champ('Prénom'), 'Marlène')

      expect { brouillon.purge_champ_suggestions! }.to change { brouillon.champ_suggestions.count }.to(0)
    end

    it 'deletes the suggestions the dossier is the source of' do
      suggest(brouillon, type_de_champ('Prénom'), 'Marlène')

      expect { source.purge_champ_suggestions! }.to change { brouillon.champ_suggestions.count }.to(0)
    end
  end
end
