# frozen_string_literal: true

describe TagsSubstitutionConcern, type: :model do
  let(:public_type_de_champs) { [] }
  let(:private_type_de_champs) { [] }
  let(:for_individual) { false }
  let(:state) { Dossier.states.fetch(:accepte) }

  let(:service) { create(:service, nom: 'Service instructeur') }

  let(:procedure) do
    create(:procedure,
      :published,
      libelle: 'Une magnifique démarche',
      public_type_de_champs: public_type_de_champs,
      private_type_de_champs: private_type_de_champs,
      for_individual: for_individual,
      service: service,
      organisation: nil)
  end

  let(:template_concern) do
    (Class.new do
      include TagsSubstitutionConcern

      def initialize(p, s)
        @procedure = p
        self.class.const_set(:DOSSIER_STATE, s)
      end

      def procedure
        @procedure
      end
    end).new(procedure, state)
  end

  describe 'tags_substitutions' do
    let(:individual) { nil }
    let(:dossier) { create(:dossier, :en_construction, procedure:, individual:) }
    let(:tags) { Set.new([["dossier_number", "numéro de dossier"]]) }

    subject { template_concern.tags_substitutions(tags, dossier) }

    context 'dossiers metadata' do
      before { travel_to(Time.zone.local(2024, 1, 15, 12)) }
      let(:tags) do
        Set.new([
          ["dossier_number", "n° de dossier"],
          ["dossier_depose_at", "date de dépôt"],
          ["dossier_processed_at", "date d’instruction"],
          ["dossier_processed_at_with_time", "date et heure de décision"],
          ["dossier_procedure_libelle", "Nom de la démarche"],
          ["tdc_123", "Un champ"],
        ])
      end

      it do
        is_expected.to eq(
          "dossier_number" => dossier.id.to_s,
          "dossier_depose_at" => "15/01/2024",
          "dossier_processed_at" => "",
          "dossier_processed_at_with_time" => "",
          "dossier_procedure_libelle" => procedure.libelle,
          "tdc_123" => "Un champ"
        )
      end
    end

    context 'when the dossier has been processed' do
      let(:dossier) { create(:dossier, :accepte, procedure:, processed_at: Time.zone.local(2024, 3, 5, 9, 7)) }
      let(:tags) { Set.new([["dossier_processed_at_with_time", "date et heure de décision"]]) }

      it { is_expected.to eq("dossier_processed_at_with_time" => "05/03/2024 à 09:07") }
    end

    context 'when the dossier has a motivation' do
      let(:dossier) { create(:dossier, :accepte, procedure:, motivation: "Première ligne\nDeuxième ligne") }
      let(:tags) { Set.new([["dossier_motivation", "motivation"]]) }

      it 'substitutes a multiline text presentation instead of the legacy HTML' do
        presentation = subject.fetch('dossier_motivation')

        expect(presentation).to be_a(ChampPresentations::MultilineTextPresentation)
        expect(presentation.to_s).to eq("Première ligne\nDeuxième ligne")
      end
    end

    context 'when the dossier and the procedure has an individual' do
      let(:for_individual) { true }
      let(:individual) { Individual.create(nom: 'Adama', prenom: 'William', gender: 'M') }

      let(:tags) { Set.new(['individual_gender', 'individual_last_name']) }

      it { is_expected.to eq({ "individual_gender" => 'M', "individual_last_name" => "Adama" }) }
    end
  end

  describe 'replace_tags' do
    let(:individual) { nil }
    let(:etablissement) { nil }
    let(:dossier) { create(:dossier, procedure: procedure, individual: individual, etablissement: etablissement) }

    before { freeze_time }

    subject { template_concern.send(:replace_tags, template, dossier) }

    context 'when the dossier and the procedure has an individual' do
      let(:for_individual) { true }
      let(:individual) { Individual.create(nom: 'nom', prenom: 'prenom', gender: 'Mme') }

      context 'and the template use the individual tags' do
        let(:template) { '--civilité-- --nom-- --prénom--' }

        it { is_expected.to eq('Mme nom prenom') }
      end
    end

    context 'when the dossier and the procedure has an entreprise' do
      let(:for_individual) { false }

      context 'and the template use the entreprise tags' do
        let(:template) do
          '--SIREN-- --numéro de TVA intracommunautaire-- --SIRET du siège social-- --raison sociale-- --adresse--'
        end
        let(:etablissement) { create(:etablissement) }

        let(:expected_text) do
          "#{etablissement.entreprise_siren} #{etablissement.entreprise_numero_tva_intracommunautaire} #{etablissement.entreprise_siret_siege_social} #{etablissement.entreprise_raison_sociale} #{etablissement.inline_adresse}"
        end

        it { is_expected.to eq(expected_text) }
      end
    end

    context 'when the template use the groupe instructeur tags' do
      let(:template) { '--groupe instructeur--' }
      let(:state) { Dossier.states.fetch(:en_instruction) }
      let!(:dossier) { create(:dossier, procedure: procedure, individual: individual, etablissement: etablissement, state: state) }
      context 'and the dossier has a groupe instructeur' do
        label = 'Ville de Bordeaux'
        let(:gi) { create(:groupe_instructeur, label: label, procedure: procedure) }

        before do
          gi.dossiers << dossier
          dossier.update(groupe_instructeur: gi)
          dossier.reload
          procedure.reload
        end

        it do
          expect(procedure.routing_enabled?).to eq(true)
          is_expected.to eq(label)
        end
      end

      context 'and the dossier has no groupe instructeur' do
        it do
          expect(procedure.routing_enabled?).to eq(false)
          is_expected.to eq('défaut')
        end
      end
    end

    context 'when the procedure has a type de champ named libelleA et libelleB' do
      let(:public_type_de_champs) do
        [
          { libelle: 'libelleA' },
          { libelle: "libelle\xc2\xA0B".encode('utf-8') },
        ]
      end

      context 'and the template is nil' do
        let(:template) { nil }

        it { is_expected.to eq('') }
      end

      context 'and it is not used in the template' do
        let(:template) { '' }
        it { is_expected.to eq('') }
      end

      context 'and they are used in the template' do
        let(:template) { '--libelleA-- --libelle B--' }

        context 'and their value in the dossier are nil' do
          it { is_expected.to eq(' ') }
        end

        context 'and their value in the dossier are not nil' do
          before do
            dossier.public_root_champs
              .find { |champ| champ.libelle == 'libelleA' }
              .update(value: 'libelle1')

            dossier.public_root_champs
              .find { |champ| champ.libelle == "libelle\xc2\xA0B".encode('utf-8') }
              .update(value: 'libelle2')
          end

          it { is_expected.to eq('libelle1 libelle2') }
        end
      end
    end

    context 'when the procedure has a type de champ with apostrophes' do
      let(:public_type_de_champs) do
        [
          { libelle: "Intitulé de l'’«\"évènement\"»’" },
        ]
      end

      context 'and they are used in the template' do
        let(:template) { "--Intitulé de l'’«\"évènement\"»’--" }

        context 'and their value in the dossier are not nil' do
          before do
            dossier.public_root_champs
              .find { |champ| champ.libelle == "Intitulé de l'’«\"évènement\"»’" }
              .update(value: 'ceci est mon évènement')
          end

          it { is_expected.to eq('ceci est mon évènement') }
        end
      end
    end

    context 'when the procedure has a type de champ with double dash (--)' do
      let(:public_type_de_champs) do
        [
          { libelle: "bon pote -- c’est top" },
        ]
      end

      context 'and they are used in the template' do
        let(:template) { "--bon pote __ c’est top--" }

        context 'and their value in the dossier are not nil' do
          before do
            dossier.public_root_champs
              .find { |champ| champ.libelle == "bon pote -- c’est top" }
              .update(value: 'ceci est mon évènement')
          end

          it { is_expected.to eq('ceci est mon évènement') }
        end
      end
    end

    context 'when the procedure has a type de champ repetition' do
      let(:template) { '--Répétition--' }
      let(:public_type_de_champs) { [{ type: :repetition, libelle: 'Répétition', mandatory: true, children: [{ libelle: 'Nom' }, { libelle: 'Prénom' }] }] }
      let(:dossier) { create(:dossier, procedure:) }

      before do
        repetition = dossier.public_root_champs.find(&:repetition?)
        repetition.add_row(updated_by: 'test')
        paul_champs, pierre_champs = repetition.rows.map(&:flat_children)

        champ_for_update(paul_champs.first).update(value: 'Paul')
        champ_for_update(paul_champs.last).update(value: 'Chavard')

        champ_for_update(pierre_champs.first).update(value: 'Pierre')
        champ_for_update(pierre_champs.last).update(value: 'de La Morinerie')
      end

      it { is_expected.to eq("Répétition\n\nNom : Paul\nPrénom : Chavard\n\nNom : Pierre\nPrénom : de La Morinerie") }
    end

    context 'when the type de champ repetition is hidden by a condition' do
      include Logic

      let(:template) { '--Répétition--' }
      let(:public_type_de_champs) do
        [
          { type: :yes_no, libelle: 'Avec répétition', stable_id: 1 },
          { type: :repetition, libelle: 'Répétition', stable_id: 2, condition: ds_eq(champ_value(1), constant(true)), children: [{ libelle: 'Nom' }] },
        ]
      end
      let(:dossier) { create(:dossier, procedure:) }

      before do
        repetition = dossier.public_root_champs.find(&:repetition?)
        repetition.add_row(updated_by: 'test')
        repetition.rows.flat_map(&:flat_children).each { champ_for_update(it).update(value: 'Paul') }
        champ_for_update(dossier.public_root_champs.find(&:yes_no?)).update(value: 'false')
        dossier.reload
      end

      it { is_expected.to eq('') }
    end

    context 'when the procedure has a type de champ carte' do
      let(:template) { '--Carte--' }
      let(:public_type_de_champs) { [{ type: :carte, libelle: 'Carte' }] }
      let(:dossier) { create(:dossier, procedure:) }
      let(:champ) { dossier.public_root_champs.find { _1.type_de_champ.type_champ == 'carte' } }

      before { dossier.reload }

      context 'with cadastre geo areas' do
        before do
          create(:geo_area, :cadastre, champ_data: champ)
          create(:geo_area, :cadastre, champ_data: champ, properties: { numero: '0103', section: 'CD', prefixe: '000', commune: '75056', contenance: 5678, id: '75056000CD0103' })
          dossier.reload
        end

        it { is_expected.to include('Parcelle n°') }
      end

      context 'with legacy cadastre geo areas' do
        before do
          create(:geo_area, :legacy_cadastre, champ_data: champ, properties: { numero: '42', section: 'A11', code_com: '127', code_dep: '75', code_arr: '000', surface_parcelle: 1234, surface_intersection: 1234 })
          dossier.reload
        end

        it { is_expected.to include('Parcelle n°') }
      end

      context 'with selection_utilisateur polygon' do
        before do
          create(:geo_area, :selection_utilisateur, :polygon, champ_data: champ)
          dossier.reload
        end

        it { is_expected.to include('surface') }
      end

      context 'with selection_utilisateur line_string' do
        before do
          create(:geo_area, :selection_utilisateur, :line_string, champ_data: champ)
          dossier.reload
        end

        it { is_expected.to include('ligne') }
      end

      context 'with selection_utilisateur point' do
        before do
          create(:geo_area, :selection_utilisateur, :point, champ_data: champ)
          dossier.reload
        end

        it { is_expected.to include("(46.538477, 2.42844)") }
      end

      context 'with no geo areas' do
        it { is_expected.to eq('') }
      end
    end

    context 'when the procedure has a linked drop down menus type de champ' do
      let(:type_de_champ) { procedure.draft_revision.type_de_champs.first }
      let(:public_type_de_champs) { [{ type: :linked_drop_down_list, libelle: 'libelle', options: ["--primo--", "secundo"] }] }
      let(:template) { 'tout : --libelle--, primaire : --libelle/primaire--, secondaire : --libelle/secondaire--' }

      context 'and the champ has no value' do
        it { is_expected.to eq('tout : , primaire : , secondaire : ') }
      end

      context 'and the champ has a primary value' do
        before do
          dossier.champ_for_update(type_de_champ, updated_by: 'test').update(primary_value: 'primo')
          dossier.reload
        end

        it { is_expected.to eq('tout : primo, primaire : primo, secondaire : ') }

        context 'and the champ has a secondary value' do
          before do
            dossier.champ_for_update(type_de_champ, updated_by: 'test').update(secondary_value: 'secundo')
            dossier.reload
          end

          it { is_expected.to eq('tout : primo / secundo, primaire : primo, secondaire : secundo') }

          context 'and the same libelle is used by a header' do
            let(:public_type_de_champs) do
              [
                { type: :linked_drop_down_list, libelle: 'libelle', options: ["--primo--", "secundo"] },
                { type: :header_section, libelle: 'libelle' },
              ]
            end

            it { is_expected.to eq('tout : primo / secundo, primaire : primo, secondaire : secundo') }
          end
        end
      end
    end

    context 'when the procedure has a dropdown type de champ with referentiel' do
      let(:referentiel) { create(:csv_referentiel, :with_items) }
      let(:public_type_de_champs) { [{ type: :drop_down_list }] }
      let(:template) { "--tdc#{dropdown_list_tdc.stable_id}/option-- --tdc#{dropdown_list_tdc.stable_id}/poids_g--" }
      let(:dropdown_list_tdc) { procedure.active_revision.type_de_champs.first }

      before do
        dropdown_list_tdc.update(referentiel:, drop_down_mode: 'advanced')
        champ = dossier.public_root_champs.first
        item = referentiel.items.first
        champ.update(value: item.id)
      end

      it { is_expected.to eq('fromage 60') }
    end

    context 'when the user requests the service' do
      let(:template) { 'Dossier traité par --nom du service--' }

      context 'and there is a service' do
        it { is_expected.to eq("Dossier traité par #{service.nom}") }
      end

      context 'and there is no service yet' do
        let(:service) { nil }
        it { is_expected.to eq("Dossier traité par ") }
      end
    end

    context 'when the dossier has a motivation' do
      let(:dossier) { create(:dossier, :accepte, procedure:, motivation: 'motivation') }

      context 'and the template has some dossier tags' do
        let(:template) { '--motivation-- --numéro du dossier--' }

        it { is_expected.to eq("<p>motivation</p> #{dossier.id}") }
      end
    end

    context 'when the procedure has a type de champ prive named libelleA' do
      let(:private_type_de_champs) { [{ libelle: 'libelleA' }] }

      context 'and it is used in the template' do
        let(:template) { '--libelleA--' }

        context 'and its value in the dossier is not nil' do
          before { dossier.private_root_champs.first.update(value: 'libelle1') }

          it { is_expected.to eq('libelle1') }
        end
      end
    end

    context 'when the dossier is en construction' do
      let(:state) { Dossier.states.fetch(:en_construction) }
      let(:template) { '--libelleA--' }

      context 'champs privés are not valid tags' do
        # The dossier just transitionned from brouillon to en construction,
        # so champs private are not valid tags yet

        let(:private_type_de_champs) { [{ libelle: 'libelleA' }] }

        it { is_expected.to eq('--libelleA--') }
      end

      context 'champs publics are valid tags' do
        let(:public_type_de_champs) { [{ libelle: 'libelleA' }] }

        before { dossier.public_root_champs.first.update(value: 'libelle1') }

        it { is_expected.to eq('libelle1') }
      end
    end

    context 'when the procedure has 2 types de champ date and datetime' do
      let(:public_type_de_champs) do
        [
          { type: :date, libelle: TypeDeChamp.type_champs.fetch(:date) },
          { type: :datetime, libelle: TypeDeChamp.type_champs.fetch(:datetime) },
        ]
      end

      context 'and the are used in the template' do
        let(:template) { '--date-- --datetime--' }

        context 'and its value in the dossier are not nil' do
          before do
            dossier.public_root_champs
              .find { |champ| champ.type_champ == TypeDeChamp.type_champs.fetch(:date) }
              .update(value: '2017-04-15')

            dossier.public_root_champs
              .find { |champ| champ.type_champ == TypeDeChamp.type_champs.fetch(:datetime) }
              .update(value: '2017-09-13 09:00')
          end

          it { is_expected.to eq('15 avril 2017 13 septembre 2017 09:00') }
        end
      end
    end

    context "when using a date tag" do
      let(:instructeur) { create(:instructeur) }
      let(:etablissement) { create(:etablissement) }

      before do
        travel_to Time.zone.local(2001, 2, 3)
        dossier.passer_en_construction!

        travel_to Time.zone.local(2003, 1, 3)
        dossier.touch(:last_champ_updated_at)

        travel_to Time.zone.local(2004, 5, 6)
        dossier.passer_en_instruction!(instructeur: instructeur)

        travel_to Time.zone.local(2007, 8, 9, 14, 30)
        dossier.accepter!(instructeur: instructeur)
      end

      it 'replaces date tags', :slow, :aggregate_failures do
        expect(template_concern.send(:replace_tags, '--date de dépôt--', dossier)).to eq('03/02/2001')
        expect(template_concern.send(:replace_tags, '--date de passage en instruction--', dossier)).to eq('06/05/2004')
        expect(template_concern.send(:replace_tags, '--date de décision--', dossier)).to eq('09/08/2007')
        expect(template_concern.send(:replace_tags, '--date et heure de décision--', dossier)).to eq('09/08/2007 à 14:30')
        expect(template_concern.send(:replace_tags, '--date de mise à jour--', dossier)).to eq('03/01/2003')
      end
    end

    context "with date decision sva/svr" do
      let(:template) { '--date prévisionnelle SVA/SVR--' }
      let(:procedure) { create(:procedure, :published, :sva) }
      let(:etablissement) { create(:etablissement) }
      let(:state) { dossier.state }

      before do
        dossier.passer_en_construction!
        dossier.process_sva_svr!
        dossier.update(sva_svr_decision_on: Date.parse("2024-09-20"))
      end

      it { is_expected.to eq('20/09/2024') }
    end

    context "with a contact information name tag" do
      let(:template) { '--nom du service instructeur--' }
      let(:procedure) { create(:procedure, :routee) }
      let(:etablissement) { create(:etablissement) }
      let(:groupe_instructeur) { procedure.defaut_groupe_instructeur }
      let!(:contact_information) { create(:contact_information, groupe_instructeur:, nom: 'Service local') }

      before { dossier.passer_en_construction! }

      it { is_expected.to eq('Service local') }
    end

    context "when the template has a libellé démarche tag" do
      let(:template) { 'body --libellé démarche--' }

      it { is_expected.to eq('body Une magnifique démarche') }
    end

    context "match breaking and non breaking spaces" do
      let(:template) { '--mon tag--' }
      let(:public_type_de_champs) { [{ libelle: "mon\u00A0tag" }] }

      before { dossier.public_root_champs.first.update(value: 'valeur') }

      it 'treats all kinds of space as equivalent', :aggregate_failures do
        # tag with NBSP in template, champ with NBSP in libelle
        expect(template_concern.send(:replace_tags, "--mon\u00A0tag--", dossier)).to eq('valeur')
        # tag with regular space in template, champ with NBSP in libelle
        expect(template_concern.send(:replace_tags, '--mon tag--', dossier)).to eq('valeur')
      end
    end

    context 'when generating a document for a dossier that is not termine' do
      let(:dossier) { create(:dossier, procedure:) }
      let(:template) { 'text --motivation-- --date de décision--' }
      let(:state) { Dossier.states.fetch(:en_instruction) }

      subject { template_concern.send(:replace_tags, template, dossier) }

      it "does not treat motivation or date de décision as tags" do
        is_expected.to eq('text --motivation-- --date de décision--')
      end
    end

    context 'when procedure has revisions' do
      let(:public_type_de_champs) { [{ libelle: 'mon ancien libellé' }] }
      let(:draft_type_de_champ) { procedure.draft_revision.find_and_ensure_exclusive_use(procedure.draft_revision.type_de_champs.first.stable_id) }

      before do
        draft_type_de_champ.update(libelle: 'mon nouveau libellé')
        dossier.public_root_champs.first.update(value: 'valeur')
        procedure.publish_revision!(procedure.administrateurs.first)
      end

      it 'replaces tags using both original and revised labels', :aggregate_failures do
        expect(template_concern.send(:replace_tags, '--mon ancien libellé--', dossier)).to eq('valeur')
        expect(template_concern.send(:replace_tags, '--mon nouveau libellé--', dossier)).to eq('valeur')
      end
    end

    context 'when a type de champ within a repetition has the libellé of one outside' do
      let(:public_type_de_champs) { [{ libelle: 'Nom' }, { type: :repetition, libelle: 'Répétition', children: [{ libelle: 'Nom' }] }] }

      before { dossier.public_root_champs.first.update(value: 'valeur') }

      it 'substitutes the one outside the repetition' do
        expect(template_concern.send(:replace_tags, '--Nom--', dossier)).to eq('valeur')
      end
    end

    context 'when a champ only exists on the draft of a published procedure' do
      let(:dossier) { create(:dossier, procedure:, revision: procedure.draft_revision) }

      before do
        procedure.draft_revision.add_type_de_champ(type_champ: :text, libelle: 'champ à venir')
        dossier.public_root_champs.find { it.libelle == 'champ à venir' }.update(value: 'valeur')
      end

      it 'parses and substitutes the tag on a dossier following the draft revision (preview)' do
        expect(template_concern.send(:replace_tags, '--champ à venir--', dossier)).to eq('valeur')
      end
    end

    context 'when data contains malicious code' do
      let(:template) { '--libelleA-- --nom--' }
      context 'in individual data' do
        let(:for_individual) { true }
        let(:individual) { create(:individual, nom: '<a href="https://oops.com">name</a>') }

        it { is_expected.to eq('--libelleA-- &lt;a href=&quot;https://oops.com&quot;&gt;name&lt;/a&gt;') }
      end

      context 'in a champ' do
        let(:public_type_de_champs) { [{ libelle: 'libelleA' }] }

        before { dossier.public_root_champs.first.update(value: 'hey <a href="https://oops.com">anchor</a>') }

        it { is_expected.to eq('hey &lt;a href=&quot;https://oops.com&quot;&gt;anchor&lt;/a&gt; --nom--') }
      end
    end
  end

  describe 'tags' do
    let(:public_type_de_champs) do
      [
        { libelle: 'public' },
        { type: :header_section, libelle: 'entête de section' },
        { type: :explication, libelle: 'explication' },
      ]
    end
    let(:private_type_de_champs) { [{ libelle: 'privé' }] }

    def tags_for(state)
      klass = Class.new do
        include TagsSubstitutionConcern
        def initialize(p, s) = (@procedure = p; self.class.const_set(:DOSSIER_STATE, s))
        def procedure = @procedure
      end
      klass.new(procedure, state).tags
    end

    it 'returns appropriate tags per dossier state', :aggregate_failures do
      tags_accepte = tags_for(Dossier.states.fetch(:accepte))
      tags_instruction = tags_for(Dossier.states.fetch(:en_instruction))
      tags_construction = tags_for(Dossier.states.fetch(:en_construction))

      # champs that cannot have usager content are excluded
      expect(tags_accepte).not_to include(include({ libelle: 'entête de section' }))
      expect(tags_accepte).not_to include(include({ libelle: 'explication' }))

      # dossier terminé includes motivation, date de décision, public and privé
      expect(tags_accepte).to include(include({ libelle: 'motivation' }))
      expect(tags_accepte).to include(include({ libelle: 'date de décision' }))
      expect(tags_accepte).to include(include({ libelle: 'date et heure de décision' }))
      expect(tags_accepte).to include(include({ libelle: 'public' }))
      expect(tags_accepte).to include(include({ libelle: 'privé' }))

      # dossier en instruction excludes motivation/date de décision, includes public and privé
      expect(tags_instruction).not_to include(include({ libelle: 'motivation' }))
      expect(tags_instruction).not_to include(include({ libelle: 'date de décision' }))
      expect(tags_instruction).not_to include(include({ libelle: 'date et heure de décision' }))
      expect(tags_instruction).to include(include({ libelle: 'public' }))
      expect(tags_instruction).to include(include({ libelle: 'privé' }))

      # dossier en construction excludes motivation/date de décision/privé
      expect(tags_construction).not_to include(include({ libelle: 'motivation' }))
      expect(tags_construction).not_to include(include({ libelle: 'date de décision' }))
      expect(tags_construction).not_to include(include({ libelle: 'privé' }))
      expect(tags_construction).to include(include({ libelle: 'public' }))
    end

    context 'when generating document for dossier having conditional' do
      include Logic
      let(:state) { Dossier.states.fetch(:en_construction) }
      let(:stable_id) { 1234 }
      let(:condition) { ds_eq(champ_value(stable_id), constant(true)) }

      let(:public_type_de_champs) do
        [
          { type: :text, libelle: 'public' },
          { type: :text, libelle: 'conditional', condition: condition, mandatory: true },
        ]
      end

      subject { template_concern.tags }

      it do
        is_expected.to include(include({ libelle: 'public', conditional: false }))
        is_expected.to include(include({ libelle: 'conditional', conditional: true, mandatory: true }))
      end
    end
  end

  describe 'used_tags_for and used_type_de_champ_tags' do
    let(:text) { 'hello world --public--, --numéro du dossier--, --yolo--' }

    let(:public_type_de_champs) do
      [
        { libelle: 'public' },
        { type: :header_section, libelle: 'entête de section' },
        { type: :explication, libelle: 'explication' },
      ]
    end

    it :aggregate_failures do
      stable_id = procedure.draft_revision.type_de_champs.first.stable_id
      expect(template_concern.used_tags_for(text)).to eq(["tdc#{stable_id}", 'dossier_number', 'yolo'])
      expect(template_concern.used_type_de_champ_tags(text)).to eq([["public", stable_id], ['yolo']])
    end
  end

  describe 'tags_categorized' do
    let(:public_type_de_champs) do
      [
        { libelle: 'public' },
        { type: :email, libelle: 'email' },
      ]
    end

    it do
      categories = template_concern.tags_categorized
      expect(categories.keys).to match([:etablissement, :dossier, :champ_public])
      expect(categories[:etablissement].map { _1[:id] }).to include("entreprise_siren")
      expect(categories[:dossier].map { _1[:id] }).to include("dossier_number")
      expect(categories[:champ_public].map { _1[:libelle] }).to match_array(["public", "email"])
    end
  end

  describe 'parser' do
    it do
      tokens = TagsSubstitutionConcern::TagsParser.parse("hello world --public--, --numéro du dossier--, un test--yolo-- encore du text\n---\n encore du text --- et encore du text\n--tag--")
      expect(tokens).to eq([
        { text: "hello world " },
        { tag: "public" },
        { text: ", " },
        { tag: "numéro du dossier" },
        { text: ", un test" },
        { tag: "yolo" },
        { text: " encore du text\n" + "---\n" + " encore du text --- et encore du text\n" },
        { tag: "tag" },
      ])
    end

    it 'allow for - before tag' do
      tokens = TagsSubstitutionConcern::TagsParser.parse("-----------------\nhello --yolo-- --  before-- --after -- -- around -- world ---numéro-du - dossier--")
      expect(tokens).to eq([
        { text: "-----------------\nhello " },
        { tag: "yolo" },
        { text: " " },
        { tag: "before" },
        { text: " " },
        { tag: "after" },
        { text: " " },
        { tag: "around" },
        { text: " world -" },
        { tag: "numéro-du - dossier" },
      ])
    end

    it 'normalize white spaces' do
      tokens = TagsSubstitutionConcern::TagsParser.parse("hello --Jour(s) fixe(s)\xc2\xA0souhaité(s)\xc2\xA0:-- world --B.8 COMMUNE&nbsp; o\xC3\xB9 est&nbsp;situ\xC3\xA9e le site d’exploitation--".encode('utf-8'))
      expect(tokens).to eq([
        { text: "hello " },
        { tag: "Jour(s) fixe(s) souhaité(s) :" },
        { text: " world " },
        { tag: "B.8 COMMUNE  où est située le site d’exploitation" },
      ])
    end
  end
end
