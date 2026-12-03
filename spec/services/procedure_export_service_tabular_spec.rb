# frozen_string_literal: true

require 'csv'

describe ProcedureExportService do
  let(:instructeur) { create(:instructeur) }
  let(:procedure) { create(:procedure, public_type_de_champs:, for_individual:, ask_birthday: true, instructeurs: [instructeur]) }
  let(:service) { ProcedureExportService.new(procedure, procedure.dossiers, instructeur, export_template) }
  let(:for_individual) { true }
  let(:public_type_de_champs) do
    [
      { type: :text, libelle: "first champ", mandatory: true, stable_id: 1 },
      { type: :communes, libelle: "Commune", mandatory: true, stable_id: 17 },
      { type: :piece_justificative, libelle: "PJ", stable_id: 30 },
      {
        type: :repetition, mandatory: true, stable_id: 7, libelle: "Champ répétable", children:
        [
          { type: 'text', libelle: 'child first champ', stable_id: 8 },
          { type: 'text', libelle: 'child second champ', stable_id: 9 },
        ],
      },
    ]
  end
  let(:exported_columns) { [] }

  describe 'to_xlsx' do
    let(:kind) { 'xlsx' }
    let(:export_template) { create(:export_template, kind:, exported_columns:, groupe_instructeur: procedure.defaut_groupe_instructeur) }
    let(:dossiers_sheet) { subject.sheets.first }
    let(:etablissements_sheet) { subject.sheets.second }
    let(:avis_sheet) { subject.sheets.third }
    let(:repetition_sheet) { subject.sheets.fourth }

    subject do
      service
        .to_xlsx
        .open { |f|
          xlsx = SimpleXlsxReader.open(f.path)
          # Slurp all data at once for each sheet
          xlsx.sheets.each { |sheet| sheet.rows.slurp }
          xlsx
        }
    end

    describe 'sheets' do
      it 'should have a sheet for each record type' do
        expect(subject.sheets.map(&:name)).to eq(['Dossiers', 'Etablissements', 'Avis'])
      end
    end

    describe 'Dossiers sheet' do
      context 'with multiple columns' do
        let(:exported_columns) do
          [
            ExportedColumn.new(libelle: 'Date du dernier évènement', column: procedure.find_column(label: 'Date du dernier évènement')),
            ExportedColumn.new(libelle: 'Adresse électronique', column: procedure.find_column(label: 'Adresse électronique')),
            ExportedColumn.new(libelle: 'Groupe instructeur', column: procedure.find_column(label: 'Groupe instructeur')),
            ExportedColumn.new(libelle: 'État du dossier', column: procedure.dossier_state_column),
            ExportedColumn.new(libelle: 'first champ', column: procedure.find_column(label: 'first champ')),
            ExportedColumn.new(libelle: 'Commune', column: procedure.find_column(label: 'Commune')),
            ExportedColumn.new(libelle: 'PJ', column: procedure.find_column(label: 'PJ')),
          ]
        end

        let!(:dossier) { create(:dossier, :en_instruction, :with_populated_champs, :with_individual, procedure: procedure) }
        let(:selected_headers) { ["Adresse électronique", "first champ", "Commune", "Groupe instructeur", "Date du dernier évènement", "État du dossier", "PJ"] }

        it 'should have only headers from export template' do
          expect(dossiers_sheet.headers).to match_array(selected_headers)
        end

        it 'should have data' do
          expect(procedure.dossiers.count).to eq 1
          expect(dossiers_sheet.data.size).to eq 1

          expect(dossiers_sheet.data).to match_array([[anything, dossier.user_email_for_display, "défaut", "En instruction", "text", "Coye-la-Forêt", "toto.txt"]])
        end
      end

      context 'with multiple groupe instructeur' do
        let(:exported_columns) { [ExportedColumn.new(libelle: 'Groupe instructeur', column: procedure.find_column(label: 'Groupe instructeur'))] }
        let(:public_type_de_champs) { [] }

        before do
          create(:groupe_instructeur, label: '2', procedure:)
          create(:dossier, :en_instruction, procedure:)
        end

        it 'find groupe instructeur data' do
          expect(dossiers_sheet.headers).to include('Groupe instructeur')
          expect(dossiers_sheet.data[0][dossiers_sheet.headers.index('Groupe instructeur')]).to eq('défaut')
        end
      end

      context 'with multiple pjs' do
        let(:public_type_de_champs) { [{ type: :piece_justificative, libelle: "PJ" }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'PJ', column: procedure.find_column(label: 'PJ'))] }
        before do
          dossier = create(:dossier, :en_instruction, :with_populated_champs, procedure:)
          dossier.public_flat_champs
            .find { _1.is_a? Champs::PieceJustificativeChamp }
            .piece_justificative_file
            .attach(io: StringIO.new("toto"), filename: "toto.txt", content_type: "text/plain")
        end
        it { expect(dossiers_sheet.data.last.last).to eq "toto.txt, toto.txt" }
      end

      context 'with TypeDeChamp::PieceJustificativeTypeDeChamp (titre_identite)' do
        let(:public_type_de_champs) { [{ type: :piece_justificative, libelle: "Titre d'identité", nature: :titre_identite }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: "Titre d'identité – filled", column: procedure.find_column(label: "Titre d'identité – filled"))] }
        before { create(:dossier, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to eq 'présent' }
      end

      context 'with TypeDeChamp::MutlipleDropDownListTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :multiple_drop_down_list, libelle: "multiple_drop_down_list", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'Date du dernier évènement', column: procedure.find_column(label: 'multiple_drop_down_list'))] }
        before { create(:dossier, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to eq "val1, val2" }
      end

      context 'with TypeDeChamp:YesNoTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :yes_no, libelle: "yes_no", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'yes_no', column: procedure.find_column(label: 'yes_no'))] }
        before { create(:dossier, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to eq true }
      end

      context 'with TypeDeChamp:CheckboxTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :checkbox, libelle: "checkbox", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'checkbox', column: procedure.find_column(label: 'checkbox'))] }
        before { create(:dossier, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to eq true }
      end

      context 'with TypeDeChamp:DecimalNumberTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :decimal_number, libelle: "decimal", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'decimal', column: procedure.find_column(label: 'decimal'))] }
        before { create(:dossier, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to eq 42.1 }
      end

      context 'with TypeDeChamp:IntegerNumberTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :integer_number, libelle: "integer", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'integer', column: procedure.find_column(label: 'integer'))] }
        before { create(:dossier, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to eq 42.0 }
      end

      context 'with TypesDeChamp::LinkedDropDownListTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :linked_drop_down_list, libelle: "linked_drop_down_list", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'linked_drop_down_list', column: procedure.find_column(label: 'linked_drop_down_list'))] }
        before { create(:dossier, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to eq "primary / secondary" }
      end

      context 'with TypesDeChamp::DateTimeTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :datetime, libelle: "datetime", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'datetime', column: procedure.find_column(label: 'datetime'))] }
        let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
        before { dossier }
        it do
          champ_value = Time.zone.parse(dossier.champ_data.first.value)
          offset = champ_value.utc_offset
          sheet_value = Time.zone.at(dossiers_sheet.data.last.last - offset.seconds)
          expect(sheet_value).to eq(champ_value.round)
        end
      end

      context 'with TypesDeChamp::TextAreaTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :textarea, libelle: "textarea", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'textarea', column: procedure.find_column(label: 'textarea'))] }
        let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
        before do
          dossier
            .public_flat_champs
            .first
            .update(value: "franco￾allemand")
        end
        it 'can be read with BOM content' do
          expect(dossiers_sheet.data.last.last).to eq "franco allemand"
        end
      end

      context 'with TypesDeChamp::Date' do
        let(:public_type_de_champs) { [{ type: :date, libelle: "date", mandatory: true }] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'date', column: procedure.find_column(label: 'date'))] }
        before { create(:dossier, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to be_an_instance_of(Date) }
      end

      context 'with TypesDeChamp::DossierLinkTypeDeChamp' do
        let(:public_type_de_champs) { [{ type: :dossier_link, libelle: "dossier_link" }] }
        let(:labels) { ['dossier_link – N° dossier', 'dossier_link – Date de dépôt du dossier', 'dossier_link – Intitulé de la démarche', 'dossier_link – Service porteur de la démarche'] }
        let(:exported_columns) { labels.map { ExportedColumn.new(libelle: it, column: procedure.find_column(label: it)) } }
        let(:linked_procedure) { create(:procedure, libelle: 'Démarche liée', service: create(:service, nom: 'Service lié')) }
        let(:linked_dossier) { create(:dossier, :en_construction, procedure: linked_procedure).tap { it.update_columns(depose_at: Time.zone.local(2026, 3, 4, 10)) } }
        let(:champ) { create(:dossier, :en_construction, procedure:).champ_data.first }
        before { champ.update!(value: linked_dossier.id) }
        it do
          expect(dossiers_sheet.headers.last(4)).to eq(labels)
          expect(dossiers_sheet.data.last.last(4)).to eq([linked_dossier.id.to_s, Date.new(2026, 3, 4), 'Démarche liée', 'Service lié'])
        end

        it 'exports the recorded names after the procedure and service have been renamed' do
          linked_procedure.update!(libelle: 'Nouveau nom')
          linked_procedure.service.update!(nom: 'Nouveau service')

          expect(dossiers_sheet.data.last.last(2)).to eq(['Démarche liée', 'Service lié'])
        end

        context 'when the link has no resolved procedure' do
          before { champ.update_columns(value: linked_dossier.id.to_s, value_json: nil) }
          it { expect(dossiers_sheet.data.last.last(3)).to eq([nil, nil, nil]) }
        end

        context 'with dossiers linked to distinct procedures' do
          def link_dossiers(count)
            create_list(:procedure, count).each do |target|
              create(:dossier, :en_construction, procedure:).champ_data.first.update_columns(value: '1', value_json: { procedure_title: target.libelle, procedure_agency: target.organisation_name })
            end
          end

          def count_export_queries(format, matching)
            Current.reset
            fresh_procedure = Procedure.find(procedure.id)
            fresh_template = ExportTemplate.find(export_template.id)
            count_queries(matching:) { ProcedureExportService.new(fresh_procedure, fresh_procedure.dossiers, instructeur, fresh_template).public_send(format) }
          end

          before do
            export_template
            link_dossiers(2)
          end

          it 'queries the procedures as often for twice as many dossiers' do
            count_with_3 = count_export_queries(:to_xlsx, /"procedures"/)

            link_dossiers(3)
            count_with_6 = count_export_queries(:to_xlsx, /"procedures"/)

            expect(procedure.dossiers.count).to eq(6)
            expect(count_with_6).to eq(count_with_3)
          end

          it 'does not query the observed procedures of an unlimited champ' do
            observed_ids_query = /SELECT DISTINCT.*procedure_title/
            expect(count_queries(matching: observed_ids_query) { procedure.find_column(label: 'dossier_link – Intitulé de la démarche').options_for_dossiers(instructeur.dossiers) }).to eq(1)

            [:to_csv, :to_xlsx, :to_ods].each do |format|
              expect(count_export_queries(format, observed_ids_query)).to eq(0), format.to_s
            end
          end
        end
      end

      context 'with DossierColumn as datetime' do
        let(:public_type_de_champs) { [] }
        let(:exported_columns) { [ExportedColumn.new(libelle: 'Date de passage en instruction', column: procedure.find_column(label: 'Date de passage en instruction'))] }
        before { create(:dossier, :en_instruction, :with_populated_champs, procedure:) }
        it { expect(dossiers_sheet.data.last.last).to be_an_instance_of(Time) }
      end
    end

    describe 'Etablissement sheet' do
      let(:public_type_de_champs) { [{ type: :siret, libelle: 'siret', stable_id: 40 }] }
      let(:exported_columns) do
        [
          ExportedColumn.new(libelle: "N° dossier", column: procedure.find_column(label: "N° dossier")),
          ExportedColumn.new(libelle: "Demandeur", column: procedure.find_column(label: "Demandeur")),
          ExportedColumn.new(libelle: "siret", column: procedure.find_column(label: "siret")),
        ]
      end
      let(:procedure) { create(:procedure, :published, public_type_de_champs:) }
      let!(:dossier) { create(:dossier, :en_instruction, :with_populated_champs, :with_entreprise, procedure: procedure) }

      let(:dossier_etablissement) { etablissements_sheet.data[1] }
      let(:champ_etablissement) { etablissements_sheet.data[0] }

      it 'should have siret header in dossiers sheet' do
        expect(dossiers_sheet.headers).to include('siret')
      end

      it 'should have headers in etablissement sheet' do
        expect(etablissements_sheet.headers).to eq([
          "Dossier ID",
          "Champ",
          "Établissement SIRET",
          "Etablissement enseigne",
          "Établissement siège social",
          "Établissement NAF",
          "Établissement libellé NAF",
          "Établissement Adresse",
          "Établissement numero voie",
          "Établissement type voie",
          "Établissement nom voie",
          "Établissement complément adresse",
          "Établissement code postal",
          "Établissement localité",
          "Établissement code INSEE localité",
          "Entreprise SIREN",
          "Entreprise capital social",
          "Entreprise numero TVA intracommunautaire",
          "Entreprise forme juridique",
          "Entreprise forme juridique code",
          "Entreprise nom commercial",
          "Entreprise raison sociale",
          "Entreprise SIRET siège social",
          "Entreprise code effectif entreprise",
          "Entreprise date de création",
          "Entreprise état administratif",
          "Entreprise nom",
          "Entreprise prénom",
          "Association RNA",
          "Association titre",
          "Association objet",
          "Association date de création",
          "Association date de déclaration",
          "Association date de publication",
        ])
      end
    end

    describe 'Avis sheet' do
      let!(:dossier) { create(:dossier, :en_instruction, :with_populated_champs, :with_individual, procedure: procedure) }
      let!(:avis) { create(:avis, :with_answer, dossier: dossier) }

      it 'should have headers and data' do
        expect(avis_sheet.headers).to eq([
          "Dossier ID",
          "Introduction",
          "Réponse",
          "Question",
          "Réponse oui/non",
          "Créé le",
          "Répondu le",
          "Instructeur",
          "Expert",
        ])
        expect(avis_sheet.data.size).to eq(1)
      end
    end

    describe 'Repetitions sheet' do
      let(:exported_columns) do
        [
          ExportedColumn.new(libelle: "Champ répétable – child second champ", column: procedure.find_column(label: "Champ répétable – child second champ")),
        ]
      end
      let!(:dossiers) do
        [
          create(:dossier, :en_instruction, :with_populated_champs, :with_individual, procedure: procedure),
          create(:dossier, :en_instruction, :with_populated_champs, :with_individual, procedure: procedure),
        ]
      end

      describe 'sheets' do
        it 'should have a sheet for repetition' do
          expect(subject.sheets.map(&:name)).to eq(['Dossiers', 'Etablissements', 'Avis', '(7) Champ repetable'])
        end
      end

      it 'should have headers' do
        expect(repetition_sheet.headers).to eq([
          "Dossier ID", "Ligne", "Champ répétable – child second champ",
        ])
      end

      it 'should have data' do
        expect(repetition_sheet.data.size).to eq 4
      end
    end

    describe 'Repetitions in the Dossiers sheet' do
      let(:child_libelle) { 'Champ répétable – child second champ' }
      let(:export_template) { create(:export_template, kind:, exported_columns:, repetition_layout: 'inline', groupe_instructeur: procedure.defaut_groupe_instructeur) }
      let(:exported_columns) do
        [
          ExportedColumn.new(libelle: 'first champ', column: procedure.find_column(label: 'first champ')),
          ExportedColumn.new(libelle: child_libelle, column: procedure.find_column(label: child_libelle)),
        ]
      end

      before { create(:dossier, :en_instruction, :with_populated_champs, :with_individual, procedure:) }

      it 'has no sheet for the repetition' do
        expect(subject.sheets.map(&:name)).to eq(['Dossiers', 'Etablissements', 'Avis'])
      end

      it 'flattens the repetition in the Dossiers sheet' do
        expect(dossiers_sheet.headers).to eq(['first champ', "#{child_libelle} [1]", "#{child_libelle} [2]"])
      end
    end
  end

  describe 'to_ods' do
    include ZipHelpers

    let(:child_libelle) { 'Champ répétable – child second champ' }
    let(:exported_columns) do
      [
        ExportedColumn.new(libelle: 'first champ', column: procedure.find_column(label: 'first champ')),
        ExportedColumn.new(libelle: child_libelle, column: procedure.find_column(label: child_libelle)),
      ]
    end
    let(:export_template) { create(:export_template, kind: 'ods', exported_columns:, repetition_layout:, groupe_instructeur: procedure.defaut_groupe_instructeur) }
    let(:content) { service.to_ods.open { read_zip_file_content(it.path, 'content.xml').force_encoding('UTF-8') } }

    before { create(:dossier, :en_instruction, :with_populated_champs, :with_individual, procedure:) }

    context 'in the Dossiers sheet' do
      let(:repetition_layout) { 'inline' }

      it 'flattens the repetition without a sheet for it' do
        expect(content).to include("#{child_libelle} [2]")
        expect(content).not_to include('table:name="(7)')
      end
    end

    context 'in a separate sheet' do
      let(:repetition_layout) { 'sheet' }

      it 'keeps a sheet for the repetition' do
        expect(content).to include('table:name="(7)')
        expect(content).not_to include("#{child_libelle} [1]")
      end
    end
  end

  describe 'to_csv' do
    let(:export_template) { create(:export_template, kind: 'csv', exported_columns:, groupe_instructeur: procedure.defaut_groupe_instructeur) }
    let(:csv) { service.to_csv.open { |f| CSV.read(f.path, headers: true) } }
    let(:bloc) { procedure.active_revision.public_root_type_de_champs.find(&:repetition?) }
    let(:child_libelle) { 'Champ répétable – child second champ' }

    before do
      create(:dossier, :en_instruction, :with_populated_champs, :with_individual, procedure:)
      dossier = create(:dossier, :en_instruction, :with_populated_champs, :with_individual, procedure:)
      dossier.repetition_remove_row(bloc, dossier.champ(bloc.public_id(nil)).row_ids.last, updated_by: 'test')
    end

    context 'with a checked child column' do
      let(:exported_columns) do
        [
          ExportedColumn.new(libelle: 'first champ', column: procedure.find_column(label: 'first champ')),
          ExportedColumn.new(libelle: child_libelle, column: procedure.find_column(label: child_libelle)),
        ]
      end

      it 'flattens the repetition in the single sheet' do
        expect(csv.headers).to eq(['first champ', "#{child_libelle} [1]", "#{child_libelle} [2]"])
      end

      it 'leaves the cells of the missing rows empty' do
        expect(csv.map { it["#{child_libelle} [2]"] }).to contain_exactly('text', nil)
      end
    end

    context 'with a maximum number of rows set by the administrateur' do
      let(:repetition_limits) { { limit_repetitions: true, max_repetitions: 3 } }
      let(:public_type_de_champs) do
        [
          { type: :text, libelle: 'first champ', stable_id: 1 },
          {
            type: :repetition, stable_id: 7, libelle: 'Champ répétable', **repetition_limits, children:
            [
              { type: 'text', libelle: 'child first champ', stable_id: 8 },
              { type: 'text', libelle: 'child second champ', stable_id: 9 },
            ],
          },
        ]
      end
      let(:exported_columns) { [ExportedColumn.new(libelle: child_libelle, column: procedure.find_column(label: child_libelle))] }
      let(:repetition_headers) { csv.headers.grep(/\A#{child_libelle} \[/) }

      it 'exports as many columns as the maximum' do
        expect(repetition_headers).to eq((1..3).map { "#{child_libelle} [#{it}]" })
      end

      context 'when a dossier has more rows than the maximum' do
        let(:repetition_limits) { { limit_repetitions: true, max_repetitions: 1 } }

        it 'keeps every row' do
          expect(repetition_headers).to eq(["#{child_libelle} [1]", "#{child_libelle} [2]"])
        end
      end

      context 'with only a minimum' do
        let(:repetition_limits) { { mandatory: true, limit_repetitions: true, min_repetitions: 1 } }

        it 'exports as many columns as the largest dossier' do
          expect(repetition_headers).to eq(["#{child_libelle} [1]", "#{child_libelle} [2]"])
        end
      end

      context 'when the maximum was lowered in a later revision' do
        let(:procedure) { create(:procedure, :published, public_type_de_champs:, for_individual:, instructeurs: [instructeur]) }
        let(:repetition_limits) { { limit_repetitions: true, max_repetitions: 5 } }

        before do
          procedure.draft_revision.find_and_ensure_exclusive_use(7).update!(max_repetitions: 3)
          procedure.publish_revision!(procedure.administrateurs.first)
        end

        it 'exports as many columns as the highest maximum' do
          expect(repetition_headers).to eq((1..5).map { "#{child_libelle} [#{it}]" })
        end
      end

      context 'when the limit was removed in a later revision' do
        let(:procedure) { create(:procedure, :published, public_type_de_champs:, for_individual:, instructeurs: [instructeur]) }
        let(:repetition_limits) { { limit_repetitions: true, max_repetitions: 5 } }

        before do
          procedure.draft_revision.find_and_ensure_exclusive_use(7).update!(limit_repetitions: false)
          procedure.publish_revision!(procedure.administrateurs.first)
        end

        it 'exports as many columns as the largest dossier' do
          expect(repetition_headers).to eq(["#{child_libelle} [1]", "#{child_libelle} [2]"])
        end
      end
    end

    context 'without checked child column' do
      let(:exported_columns) { [ExportedColumn.new(libelle: 'first champ', column: procedure.find_column(label: 'first champ'))] }

      it 'exports no repetition column' do
        expect(csv.headers).to eq(['first champ'])
      end
    end

    context 'without export template' do
      let(:export_template) { nil }

      it 'exports no repetition column' do
        expect(csv.headers.grep(/child/)).to be_empty
      end
    end

    context 'with a repetition in the private annotations' do
      let(:procedure) do
        create(:procedure, for_individual:, instructeurs: [instructeur],
          public_type_de_champs: [{ type: :text, libelle: 'first champ', stable_id: 1 }],
          private_type_de_champs: [{ type: :repetition, libelle: 'Suivi', stable_id: 40, children: [{ type: :text, libelle: 'Étape', stable_id: 41 }] }])
      end
      let(:bloc) { procedure.active_revision.private_root_type_de_champs.find(&:repetition?) }
      let(:exported_columns) { [ExportedColumn.new(libelle: 'Suivi – Étape', column: procedure.find_column(label: 'Suivi – Étape'))] }

      it 'flattens it too' do
        expect(csv.headers).to eq(['Suivi – Étape [1]'])
      end
    end
  end
end
