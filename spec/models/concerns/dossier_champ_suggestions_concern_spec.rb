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
end
