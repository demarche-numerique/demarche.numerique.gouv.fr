# frozen_string_literal: true

describe ReaffecterDossiersJob, type: :job do
  before_all { seed "cases/routage" }

  let(:administrateur) { administrateurs.default }
  let(:procedure) { procedures.routee }
  let(:groupe) { procedure.defaut_groupe_instructeur }
  let(:autre_groupe) { procedure.groupe_instructeurs.find_by!(label: 'deuxième groupe') }
  let!(:dossiers) { create_list(:dossier, 3, :en_construction, :with_individual, procedure:, groupe_instructeur: groupe) }

  subject { described_class.perform_now(groupe, autre_groupe, administrateur) }

  before { groupe.start_reaffectation_to!(autre_groupe) }
  after { [groupe, autre_groupe].each(&:end_reaffectation!) }

  it 'moves the dossiers to the target group with one assignment each, then ends the reaffectation' do
    subject

    expect(dossiers.map { it.reload.groupe_instructeur }).to all(eq(autre_groupe))
    expect(DossierAssignment.where(dossier: dossiers).pluck(:assigned_by)).to eq([administrateur.email] * 3)
    expect([groupe, autre_groupe].map(&:reaffectation_in_progress?)).to eq([false, false])
  end

  context 'when the group changes while the job runs' do
    let(:moved_dossier) { dossiers.first }
    let(:deleted_dossier) { dossiers.second }
    let(:arrived_dossiers) { [] }

    before do
      allow(Dossier).to receive(:lock).and_wrap_original do |original, *args|
        if arrived_dossiers.empty?
          Dossier.where(id: moved_dossier.id).update_all(groupe_instructeur_id: autre_groupe.id)
          deleted_dossier.destroy!
          arrived_dossiers << create(:dossier, :en_construction, :with_individual, procedure:, groupe_instructeur: groupe)
        end
        original.call(*args)
      end
    end

    it 'only moves the dossiers still in the group since the job started' do
      subject

      expect(DossierAssignment.where(dossier: [moved_dossier, *arrived_dossiers])).to be_empty
      expect(arrived_dossiers.first.reload.groupe_instructeur).to eq(groupe)
      expect(dossiers.third.reload.groupe_instructeur).to eq(autre_groupe)
    end
  end

  context 'when the job fails' do
    before { allow_any_instance_of(Dossier).to receive(:assign_to_groupe_instructeur).and_raise(ActiveRecord::StatementInvalid) }

    it 'ends the reaffectation and retries later' do
      expect { subject }.to have_enqueued_job(described_class)
      expect([groupe, autre_groupe].map(&:reaffectation_in_progress?)).to eq([false, false])
    end
  end
end
