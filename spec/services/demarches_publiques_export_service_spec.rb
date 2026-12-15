# frozen_string_literal: true

describe DemarchesPubliquesExportService do
  include Logic

  let(:monavis_embed) { '<a href="https://jedonnemonavis.numerique.gouv.fr/Demarches/2969?button=3308"><img src="https://jedonnemonavis.numerique.gouv.fr/static/bouton-bleu-clair.svg" alt="Je donne mon avis" /></a>' }
  let(:procedure) { create(:procedure, :published, :with_zone, :with_service, :with_type_de_champ, estimated_dossiers_count: 4, monavis_embed:) }
  let(:gzip_filename) { "demarches.json.gz" }

  after { FileUtils.rm(gzip_filename) }

  describe 'call' do
    it 'generate json for all closed procedures' do
      procedure.procedure_tags = ['Social', 'Étrangers', 'Agriculture'].map { ProcedureTag.create!(name: it) }
      expected_result = {
        id: procedure.to_typed_id,
        number: procedure.id,
        title: procedure.libelle,
        description: "Demande de subvention à l’intention des associations",
        state: 'publiee',
        declarative: nil,
        forIndividual: false,
        service: {
          nom: procedure.service.nom,
          siret: procedure.service.siret,
          organisme: "organisme",
          typeOrganisme: "association",
          departement: nil,
          etablissementAdresse: "75 rue du Louvre\n75002\nPARIS\nFRANCE",
          etablissementCodeInseeCommune: nil,
          etablissementLatitude: 48.87,
          etablissementLongitude: 2.34,
        },
        cadreJuridiqueURL: "un cadre juridique important",
        demarcheURL: Rails.application.routes.url_helpers.commencer_url(path: procedure.path),
        dpoURL: nil,
        noticeURL: nil,
        siteWebURL: "https://mon-site.gouv",
        logo: nil,
        notice: nil,
        deliberation: nil,
        dateCreation: procedure.created_at.iso8601,
        datePublication: procedure.published_at.iso8601,
        dateDerniereModification: procedure.updated_at.iso8601,
        dateDepublication: nil,
        dateFermeture: nil,
        zones: ["Ministère 1"],
        tags: ['Agriculture', 'Étrangers', 'Social'],
        dossiersCount: 4,
        jdmaId: "2969",
        revision: {
          id: procedure.active_revision.to_typed_id,
          datePublication: procedure.active_revision.published_at.iso8601,
          champDescriptors: [
            {
              id: procedure.active_revision.public_root_type_de_champs.first.to_typed_id,
              description: procedure.active_revision.public_root_type_de_champs.first.description,
              label: procedure.active_revision.public_root_type_de_champs.first.libelle,
              required: true,
              conditional: false,
              __typename: "TextChampDescriptor",
            },
          ],
          annotationDescriptors: [],
        },
      }
      DemarchesPubliquesExportService.new(gzip_filename).call

      expect(JSON.parse(deflat_gzip(gzip_filename))[0]
        .deep_symbolize_keys)
        .to eq(expected_result)
    end

    it 'tells whether each champ is conditional' do
      procedure = create(:procedure, :published, estimated_dossiers_count: 1, public_type_de_champs: [
        { type: :yes_no, libelle: 'Condition', stable_id: 1 },
        { type: :text, libelle: 'Conditionné', condition: ds_eq(champ_value(1), constant(true)) },
        { type: :text, libelle: 'Condition laissée vide', condition: empty_operator(empty, empty) },
      ])
      DemarchesPubliquesExportService.new(gzip_filename).call

      demarche = JSON.parse(deflat_gzip(gzip_filename)).find { it['number'] == procedure.id }
      expect(demarche['revision']['champDescriptors'].map { it.values_at('label', 'conditional') })
        .to eq([['Condition', false], ['Conditionné', true], ['Condition laissée vide', false]])
    end

    it 'leaves jdmaId empty when the procedure has no Je donne mon avis button' do
      procedure = create(:procedure, :published, estimated_dossiers_count: 1, monavis_embed: nil)
      DemarchesPubliquesExportService.new(gzip_filename).call

      demarche = JSON.parse(deflat_gzip(gzip_filename)).find { it['number'] == procedure.id }
      expect(demarche).to include('jdmaId' => nil)
    end

    it 'leaves the establishment data empty when API Entreprise returned nothing' do
      service = create(:service, etablissement_infos: nil, etablissement_lat: nil, etablissement_lng: nil)
      procedure = create(:procedure, :published, estimated_dossiers_count: 1, service:)
      DemarchesPubliquesExportService.new(gzip_filename).call

      demarche = JSON.parse(deflat_gzip(gzip_filename)).find { it['number'] == procedure.id }
      expect(demarche['service']).to include(
        'etablissementAdresse' => nil,
        'etablissementCodeInseeCommune' => nil,
        'etablissementLatitude' => nil,
        'etablissementLongitude' => nil
      )
    end

    it 'publishes the INSEE code of the establishment' do
      service = create(:service, etablissement_infos: { adresse: '', code_insee_localite: '75102' })
      procedure = create(:procedure, :published, estimated_dossiers_count: 1, service:)
      DemarchesPubliquesExportService.new(gzip_filename).call

      demarche = JSON.parse(deflat_gzip(gzip_filename)).find { it['number'] == procedure.id }
      expect(demarche['service']).to include('etablissementAdresse' => nil, 'etablissementCodeInseeCommune' => '75102')
    end

    it 'raises exception when procedure with bad data' do
      procedure.libelle = nil
      procedure.save(validate: false)

      expect { DemarchesPubliquesExportService.new(gzip_filename).call }.to raise_error(DemarchesPubliquesExportService::Error)
    end
  end

  def deflat_gzip(gzip_filename)
    Zlib::GzipReader.open(gzip_filename) do |gz|
      return gz.read
    end
  end
end
