# frozen_string_literal: true

describe ReaffecterDossiersJob, type: :job do
  before_all { seed "cases/routage" }

  let(:administrateur) { administrateurs.default }
  let(:procedure) { procedures.routee }
  let(:groupe) { procedure.defaut_groupe_instructeur }
  let(:autre_groupe) { procedure.groupe_instructeurs.find_by!(label: 'deuxième groupe') }
  let!(:dossiers) { create_list(:dossier, 2, :en_construction, :with_individual, procedure:, groupe_instructeur: groupe) }

  subject { described_class.perform_now(groupe, autre_groupe, administrateur) }

  before { groupe.start_reaffectation! }

  it 'moves the dossiers to the target group with one assignment each, then ends the reaffectation' do
    subject

    expect(dossiers.map { it.reload.groupe_instructeur }).to all(eq(autre_groupe))
    expect(DossierAssignment.where(dossier: dossiers).pluck(:assigned_by)).to eq([administrateur.email] * 2)
    expect(groupe.reaffectation_in_progress?).to be(false)
  end

  context 'when a dossier left the group after the batch was loaded' do
    let(:moved_dossier) { dossiers.first }

    before do
      allow_any_instance_of(Dossier).to receive(:with_lock).and_wrap_original do |original, *args, &block|
        Dossier.where(id: moved_dossier.id).update_all(groupe_instructeur_id: autre_groupe.id)
        original.call(*args, &block)
      end
    end

    it 'does not assign it again' do
      subject

      expect(DossierAssignment.where(dossier: moved_dossier)).to be_empty
      expect(DossierAssignment.where(dossier: dossiers.last).count).to eq(1)
    end
  end
end
