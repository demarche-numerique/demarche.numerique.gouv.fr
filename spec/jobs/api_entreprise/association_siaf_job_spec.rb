# frozen_string_literal: true

RSpec.describe APIEntreprise::AssociationSiafJob, type: :job do
  let(:siret) { '50480511000013' }
  let(:siren) { siret[0..8] }
  let(:etablissement) { create(:etablissement, siret: siret) }
  let(:procedure) { create(:procedure) }
  let(:procedure_id) { procedure.id }
  let(:status) { 200 }
  let(:down) { [] }

  before do
    Flipper.enable(:siaf_associations, procedure)
    allow(APIEntreprise::HealthChecker).to receive(:provider_up?) { !it.in?(down) }
    stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v3\/ministere_interieur\/siaf\/associations\/#{siren}\?/)
      .to_return(body: File.read('spec/fixtures/files/api_entreprise/siaf_associations.json'), status:)
    stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v3\/ministere_interieur\/siaf\/associations\/W123456789\/dossiers/)
      .to_return(body: File.read('spec/fixtures/files/api_entreprise/siaf_associations_dossiers.json'), status: 200)
    stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v4\/djepva\/api-association\/associations\/open_data\/#{siren}\?/)
      .to_return(body: File.read('spec/fixtures/files/api_entreprise/associations.json'), status: 200)
    allow_any_instance_of(APIEntrepriseToken).to receive(:expired?).and_return(false)
    allow_any_instance_of(APIEntrepriseToken).to receive(:can_fetch_siaf_associations?).and_return(true)
  end

  subject { described_class.perform_now(etablissement.id, procedure_id) }

  def association_rna = Etablissement.find(etablissement.id).association_rna

  it 'updates etablissement through the SIAF API' do
    subject
    refreshed = Etablissement.find(etablissement.id)
    expect(refreshed.association_rna).to eq("W123456789")
    expect(refreshed.association_titre).to eq("ASSOCIATION EXEMPLE")
    expect(refreshed.association_date_publication).to eq(Date.new(2023, 2, 7))
  end

  context 'when the SIAF call fails' do
    let(:status) { 503 }

    it 'falls back to djepva' do
      subject
      expect(association_rna).to eq("W751080001")
    end

    context 'while djepva is down too' do
      let(:down) { [:djepva_association] }

      it 'waits in the table for the cron under its own name' do
        expect { subject }.not_to raise_error
        expect(ParkedAPIEntrepriseFetch.find_by(etablissement:, job: 'AssociationSiafJob'))
          .to have_attributes(procedure_id: procedure.id, code: 503)
      end
    end
  end

  context 'while the SIAF journal is down' do
    let(:down) { [:siaf_associations_dossiers] }

    it 'reads djepva without calling SIAF' do
      subject
      expect(association_rna).to eq("W751080001")
      expect(WebMock).not_to have_requested(:get, /siaf/)
    end
  end

  context 'once the flag is removed from the procedure' do
    before { Flipper.disable(:siaf_associations, procedure) }

    it 'reads djepva' do
      subject
      expect(association_rna).to eq("W751080001")
      expect(WebMock).not_to have_requested(:get, /siaf/)
    end

    context 'while djepva is down' do
      let(:down) { [:djepva_association] }

      it 'waits in the table without calling djepva' do
        subject
        expect(WebMock).not_to have_requested(:get, /djepva/)
        expect(ParkedAPIEntrepriseFetch.find_by(etablissement:, job: 'AssociationSiafJob')).to have_attributes(code: 503)
      end
    end
  end
end
