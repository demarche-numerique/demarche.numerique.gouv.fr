# frozen_string_literal: true

describe TypesDeChampEditor::ChampComponent, type: :component do
  describe 'render' do
    let(:component) { described_class.new(type_de_champ:) }
    let(:routing_rules_stable_ids) { [] }
    let(:ineligibilite_rules_used?) { false }

    before do
      allow_any_instance_of(Procedure).to receive(:stable_ids_used_by_routing_rules).and_return(routing_rules_stable_ids)
      allow_any_instance_of(TypeDeChamp).to receive(:used_by_ineligibilite_rules?).and_return(ineligibilite_rules_used?)
      render_inline(component)
    end

    describe 'tdc dropdown' do
      let(:procedure) { create(:procedure, public_type_de_champs:) }
      let(:public_type_de_champs) { [{ type: :drop_down_list, libelle: 'Votre ville', options: ['Paris', 'Lyon', 'Marseille'] }] }
      let(:tdc) { procedure.draft_revision.type_de_champs.first }
      let(:type_de_champ) { tdc }

      context 'drop down tdc not used for routing' do
        it do
          expect(page).not_to have_text(/utilisé pour\nle routage/)
        end
      end

      context 'drop down tdc used for routing' do
        let(:routing_rules_stable_ids) { [tdc.stable_id] }

        it do
          expect(page).to have_text(/utilisé pour\nle routage/)
        end
      end

      context 'drop down tdc used for ineligibilite_rules' do
        let(:ineligibilite_rules_used?) { true }

        it do
          expect(page).to have_text(/l’éligibilité des dossiers/)
        end
      end

      context 'drop down tdc used by a reference dataset url' do
        let(:public_type_de_champs) do
          [
            { type: :drop_down_list, stable_id: 2, libelle: 'Votre ville', options: ['Paris', 'Lyon'] },
            {
              type: :referentiel,
              stable_id: 3,
              referentiel: create(:api_referentiel, :exact_match, mentioned_stable_id: 2),
            },
          ]
        end
        let(:type_de_champ) { procedure.draft_revision.type_de_champ(2) }

        it 'links to the reference dataset instead of offering to delete it' do
          expect(page).to have_text(/utilisé par\nun référentiel avancé/)
          expect(page).to have_link('un référentiel avancé', href: Rails.application.routes.url_helpers.edit_admin_procedure_referentiel_path(procedure, 3))
          expect(page).not_to have_css('.fr-icon-delete-line')
        end

        context 'and by the ineligibilite rules' do
          let(:ineligibilite_rules_used?) { true }

          it 'gives the same reason as the type menu' do
            expect(page).to have_link('un référentiel avancé')
            expect(page).not_to have_text('l’éligibilité des dossiers')
          end
        end
      end

      context 'drop down tdc not used by a reference dataset url' do
        it 'offers to delete it' do
          expect(page).not_to have_text('un référentiel avancé')
          expect(page).to have_css('.fr-icon-delete-line')
        end
      end

      context 'tdc used for prefill' do
        let(:public_type_de_champs) do
          [
            {
              type: :referentiel,
              stable_id: 1,
              referentiel: create(:api_referentiel, :exact_match, :with_exact_match_response),
              referentiel_mapping: {
                '$.jsonpath' => {
                  'prefill' => '1',
                  'type' => 'drop_down_list',
                  'prefill_stable_id' => 2,
                },
              },
            },
            { type: :drop_down_list, stable_id: 2, libelle: 'Votre ville', options: ['Paris', 'Lyon'] },
          ]
        end
        let(:type_de_champ) { procedure.draft_revision.type_de_champ(2) }
        it do
          expect(page).to have_text(/Champ prérempli/)
        end
      end
    end

    describe 'tdc explication' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :explication }]) }
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }
      it 'includes an uploader for notice_explicative' do
        expect(page).to have_css('label', text: 'Notice explicative')
        expect(page).to have_css('input[type=file]')
      end
    end

    describe 'tdc number' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: type_champ }]) }
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }
      let(:decimals_toggle) { 'Ce nombre peut comprendre des chiffres après la virgule (décimal)' }
      let(:locked_hint) { 'vous ne pouvez pas modifier son type' }
      let(:toggle_id) { ActionView::RecordIdentifier.dom_id(type_de_champ, :numeric_type_champ) }
      let(:hint_id) { ActionView::RecordIdentifier.dom_id(type_de_champ, :numeric_type_champ_hint) }

      context 'when it is an integer' do
        let(:type_champ) { :integer_number }

        it 'offers the toggle without any hint' do
          expect(page).to have_unchecked_field(decimals_toggle)
          expect(page).not_to have_text(locked_hint)
          expect(page).not_to have_text('FranceConnect')
          expect(page).not_to have_css("##{toggle_id}[aria-describedby]")
        end
      end

      context 'when it is a decimal' do
        let(:type_champ) { :decimal_number }

        it 'offers the toggle without any hint' do
          expect(page).to have_checked_field(decimals_toggle)
          expect(page).not_to have_text(locked_hint)
          expect(page).not_to have_text('FranceConnect')
        end
      end

      context 'when it is not a number' do
        let(:type_champ) { :text }

        it { expect(page).not_to have_field(decimals_toggle) }
      end

      context 'when it is used by routing' do
        let(:type_champ) { :decimal_number }
        let(:routing_rules_stable_ids) { [type_de_champ.stable_id] }

        it 'locks the toggle and says why' do
          expect(page).to have_checked_field(decimals_toggle, disabled: true)
          expect(page).to have_css("##{toggle_id}[aria-describedby='#{hint_id}']")
          expect(page).to have_css("##{hint_id}", text: I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_routing_rules", type_de_champ: type_de_champ.libelle))
        end
      end

      context 'when it is used by eligibility rules' do
        let(:type_champ) { :integer_number }
        let(:ineligibilite_rules_used?) { true }

        it 'locks the toggle and says why' do
          expect(page).to have_unchecked_field(decimals_toggle, disabled: true)
          expect(page).to have_css("##{hint_id}", text: I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_ineligibilite_rules", type_de_champ: type_de_champ.libelle))
        end
      end

      context 'when it is used by a reference dataset url' do
        let(:procedure) do
          create(:procedure, public_type_de_champs: [
            { type: :integer_number, stable_id: 2, libelle: 'Code commune' },
            {
              type: :referentiel,
              stable_id: 3,
              referentiel: create(:api_referentiel, :exact_match, mentioned_stable_id: 2),
            },
          ])
        end

        it 'locks the toggle and says it is used by a reference dataset' do
          expect(page).to have_unchecked_field(decimals_toggle, disabled: true)
          expect(page).to have_css("##{hint_id}", text: I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_referentiel_urls", type_de_champ: 'Code commune'))
        end
      end
    end

    describe 'tdc temporal' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: type_champ }]) }
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }
      let(:time_toggle) { 'Cette date comprend aussi un horaire (date et heure)' }
      let(:locked_hint) { 'vous ne pouvez pas modifier son type' }
      let(:toggle_id) { ActionView::RecordIdentifier.dom_id(type_de_champ, :temporal_type_champ) }
      let(:hint_id) { ActionView::RecordIdentifier.dom_id(type_de_champ, :temporal_type_champ_hint) }
      let(:birthdate_toggle) { 'Ce champ est une date de naissance' }

      context 'when it is a date' do
        let(:type_champ) { :date }

        it 'offers the toggle without any hint' do
          expect(page).to have_unchecked_field(time_toggle)
          expect(page).not_to have_text(locked_hint)
          expect(page).not_to have_css("##{toggle_id}[aria-describedby]")
        end
      end

      context 'when it is a datetime' do
        let(:type_champ) { :datetime }

        it 'offers the toggle without any hint' do
          expect(page).to have_checked_field(time_toggle)
          expect(page).not_to have_text(locked_hint)
        end

        it { expect(page).to have_unchecked_field(birthdate_toggle) }
      end

      context 'when it is a birthdate' do
        let(:type_champ) { :date }
        let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first.tap { it.update!(birthdate: '1') } }

        it 'only offers the FranceConnect prefill' do
          expect(page).to have_checked_field(birthdate_toggle)
          expect(page).to have_unchecked_field('Préremplir avec la date de naissance FranceConnect')
          expect(page).to have_text('Format accepté')
          expect(page).not_to have_field('Cette date doit être dans le passé')
          expect(page).not_to have_field(time_toggle)
        end
      end

      context 'when it is not a date' do
        let(:type_champ) { :text }

        it { expect(page).not_to have_field(time_toggle) }
      end

      context 'when it is used by routing' do
        let(:type_champ) { :datetime }
        let(:routing_rules_stable_ids) { [type_de_champ.stable_id] }

        it 'locks the toggle and says why' do
          expect(page).to have_checked_field(time_toggle, disabled: true)
          expect(page).to have_css("##{toggle_id}[aria-describedby='#{hint_id}']")
          expect(page).to have_css("##{hint_id}", text: I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_routing_rules", type_de_champ: type_de_champ.libelle))
          expect(page).to have_unchecked_field(birthdate_toggle, disabled: true)
        end
      end

      context 'when it is used by eligibility rules' do
        let(:type_champ) { :date }
        let(:ineligibilite_rules_used?) { true }

        it 'locks the toggle and says why' do
          expect(page).to have_unchecked_field(time_toggle, disabled: true)
          expect(page).to have_css("##{hint_id}", text: I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_ineligibilite_rules", type_de_champ: type_de_champ.libelle))
        end
      end
    end

    describe 'tdc quotient familial' do
      let(:procedure) { create(:procedure, public_type_de_champs:, private_type_de_champs: [{ type: :text }]) }

      context "when public" do
        let(:public_type_de_champs) { [{ type: :quotient_familial, libelle: 'Quotient familial' }] }
        let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }

        it 'does not have mandatory configuration' do
          expect(page).not_to have_field('Champ obligatoire')
        end
      end
    end

    describe 'tdc pre_rempli' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :pre_rempli, libelle: 'Statut' }]) }
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }

      it 'explains when the field can be used, with links to the doc' do
        expect(page).to have_css('.fr-notice--info', text: 'Vous pouvez utiliser ce champ dans votre formulaire uniquement si :')
        expect(page).to have_link('Référentiel configurable (avancé)', href: DOC_REFERENTIEL_URL)
        expect(page).to have_link('API de préremplissage', href: DOC_PREFILL_URL)
        expect(page).to have_field('Valeurs du référentiel à utiliser pour le conditionnel')
      end
    end

    describe 'select champ position' do
      let(:tdc) { procedure.draft_revision.type_de_champs.first }
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :text, libelle: 'a' }]) }
      it 'does not have select to move champs' do
        expect(page).to have_css("select##{ActionView::RecordIdentifier.dom_id(type_de_champ, :move_and_morph)}")
      end
    end
  end

  describe 'piece_justificative field' do
    let(:procedure) { create(:procedure, piece_justificative_multiple: true, public_type_de_champs: [{ type: :piece_justificative }]) }
    let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }
    let(:component) { described_class.new(type_de_champ:) }

    before do
      allow_any_instance_of(Procedure).to receive(:stable_ids_used_by_routing_rules).and_return([])
      allow_any_instance_of(TypeDeChamp).to receive(:used_by_ineligibilite_rules?).and_return(false)
      render_inline(component)
    end

    it 'displays max file size hint' do
      expect(page).to have_text("Taille maximale autorisée : 200 Mo")
    end

    it 'displays "joindre" in multi-file mention' do
      expect(page).to have_text("Les usagers pourront joindre plusieurs fichiers si nécessaire.")
      expect(page).not_to have_text("envoyer plusieurs fichiers")
    end

    context 'when pj_limit_formats is enabled' do
      let(:tdc) { procedure.draft_revision.type_de_champs.first }

      before do
        type_de_champ.update!(pj_limit_formats: true, pj_format_families: ['document_texte'])
        render_inline(described_class.new(type_de_champ:))
      end

      it 'displays tooltip with trailing ellipsis' do
        expect(page).to have_css('.fr-tooltip', text: /Exemples :.*\.\.\./)
      end
    end

    context 'when nature is titre_identite' do
      let(:tdc) { procedure.draft_revision.type_de_champs.first }

      before do
        type_de_champ.update!(nature: 'titre_identite')
        render_inline(described_class.new(type_de_champ:))
      end

      it 'does not display multi-file mention' do
        expect(page).not_to have_text("joindre plusieurs fichiers")
      end

      it 'displays accepted formats with plain extensions in bold' do
        expect(page).to have_css('strong', text: '.jpg, .jpeg, .png')
        expect(page).to have_css('strong', text: 'taille maximale de 20 Mo')
        expect(page).not_to have_text('image / scan')
      end
    end

    context 'when nature is rib' do
      let(:tdc) { procedure.draft_revision.type_de_champs.first }

      before do
        type_de_champ.update!(nature: 'rib')
        render_inline(described_class.new(type_de_champ:))
      end

      it 'does not display multi-file mention' do
        expect(page).not_to have_text("joindre plusieurs fichiers")
      end

      it 'displays accepted formats with plain extensions in bold' do
        expect(page).to have_css('strong', text: '.pdf, .doc, .docx, .jpg, .jpeg, .png')
        expect(page).not_to have_text('document texte')
      end

      it 'offers to check the account holder against the raison sociale' do
        expect(page).to have_unchecked_field('Vérifier que le titulaire du compte correspond à la raison sociale du demandeur')
      end

      context 'on a procedure for individuals' do
        let(:procedure) { create(:procedure, :for_individual, public_type_de_champs: [{ type: :piece_justificative }]) }

        it 'offers to check the account holder against the name' do
          expect(page).to have_unchecked_field('Vérifier que le titulaire du compte correspond au nom et au prénom du demandeur')
        end
      end
    end

    context 'when nature is not rib' do
      it 'does not offer the account holder check' do
        expect(page).not_to have_text('Vérifier que le titulaire du compte')
      end
    end
  end
end
