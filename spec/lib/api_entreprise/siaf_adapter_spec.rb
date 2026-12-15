# frozen_string_literal: true

describe APIEntreprise::SiafAdapter do
  let(:procedure_id) { procedures.individual.id }

  let(:body) { File.read('spec/fixtures/files/api_entreprise/siaf_associations.json') }
  let(:dossiers_body) { File.read('spec/fixtures/files/api_entreprise/siaf_associations_dossiers.json') }

  subject { adapter.to_params }

  before do
    stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v3\/ministere_interieur\/siaf\/associations\/W123456789\/dossiers/)
      .to_return(body: dossiers_body, status: 200)
    allow_any_instance_of(APIEntrepriseToken).to receive(:expired?).and_return(false)
    # CI has no API_ENTREPRISE_KEY: the instance token would read as missing.
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('API_ENTREPRISE_KEY').and_return(JWT.encode({ exp: 2.months.from_now.to_i }, nil, 'none'))
  end

  context 'when called with an RNA' do
    let(:adapter) { described_class.new('W123456789', procedure_id) }

    before do
      stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v3\/ministere_interieur\/siaf\/associations\/W123456789\?/)
        .to_return(body: body, status: 200)
    end

    it 'maps the payload to the association columns' do
      expect(subject.value!).to eq({
        "association_rna" => "W123456789",
        "association_titre" => "ASSOCIATION EXEMPLE",
        "association_objet" => "Promouvoir les activités culturelles...",
        "association_date_creation" => "2010-05-12",
        "association_date_declaration" => "2024-05-15",
        "association_date_publication" => "2023-02-07",
        "adresse" => {
          adresse_complete: "10 RUE DE LA REPUBLIQUE 21000 DIJON",
          complement: "lorem",
          numero_voie: "10",
          type_voie: "RUE",
          libelle_voie: "DE LA REPUBLIQUE",
          distribution: "lorem",
          code_insee: "21231",
          code_postal: "21000",
          commune: "DIJON",
        },
      })
    end

    context 'when the API does not know it' do
      let(:body) { '' }

      before do
        stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v3\/ministere_interieur\/siaf\/associations\/W123456789\?/)
          .to_return(body: body, status: 404)
      end

      it 'returns a Success with empty hash without calling the dossiers API' do
        expect(subject).to be_success
        expect(subject.value!).to eq({})
        expect(WebMock).not_to have_requested(:get, %r{/dossiers})
      end
    end

    context 'when the dossiers journal does not know it' do
      before do
        stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v3\/ministere_interieur\/siaf\/associations\/W123456789\/dossiers/)
          .to_return(body: '', status: 404)
      end

      it 'leaves the publication date empty' do
        expect(subject.value!["association_date_publication"]).to be_nil
      end
    end

    context 'when the association has no published Création dossier' do
      let(:dossiers_body) do
        {
          data: {
            rna: "W123456789", dossiers: [
              { type: "Modification", publication_joafe: { date: "2023-02-07" } },
            ],
          },
        }.to_json
      end

      it 'leaves the publication date empty' do
        expect(subject.value!["association_date_publication"]).to be_nil
      end
    end
  end

  context 'when called with a SIREN' do
    let(:adapter) { described_class.new('123456789', procedure_id) }

    before do
      stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v3\/ministere_interieur\/siaf\/associations\/123456789\?/)
        .to_return(body: body, status: 200)
    end

    it 'resolves the RNA from the payload for the dossiers call' do
      subject
      expect(WebMock).to have_requested(:get, %r{siaf/associations/W123456789/dossiers})
    end
  end
end
