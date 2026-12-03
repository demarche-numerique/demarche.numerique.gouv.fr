# frozen_string_literal: true

describe TypesDeChampEditor::OptionsComponent, type: :component do
  # within the properties: the options are fields of their form
  let(:component) { TypesDeChampEditor::PropertiesComponent.new(type_de_champ:) }

  def render_properties
    with_controller_class(Administrateurs::TypesDeChampController) { render_inline(component) }
  end

  describe 'render' do
    let(:routing_rules_stable_ids) { [] }
    let(:ineligibilite_rules_used?) { false }

    before do
      allow_any_instance_of(Procedure).to receive(:stable_ids_used_by_routing_rules).and_return(routing_rules_stable_ids)
      allow_any_instance_of(TypeDeChamp).to receive(:used_by_ineligibilite_rules?).and_return(ineligibilite_rules_used?)
      render_properties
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
  end

  describe 'piece_justificative field' do
    let(:procedure) { create(:procedure, piece_justificative_multiple: true, public_type_de_champs: [{ type: :piece_justificative }]) }
    let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }
    before do
      allow_any_instance_of(Procedure).to receive(:stable_ids_used_by_routing_rules).and_return([])
      allow_any_instance_of(TypeDeChamp).to receive(:used_by_ineligibilite_rules?).and_return(false)
      render_properties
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
        render_properties
      end

      it 'displays tooltip with trailing ellipsis' do
        expect(page).to have_css('.fr-tooltip', text: /Exemples :.*\.\.\./)
      end
    end

    context 'when nature is titre_identite' do
      let(:tdc) { procedure.draft_revision.type_de_champs.first }

      before do
        type_de_champ.update!(nature: 'titre_identite')
        render_properties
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
        render_properties
      end

      it 'does not display multi-file mention' do
        expect(page).not_to have_text("joindre plusieurs fichiers")
      end

      it 'displays accepted formats with plain extensions in bold' do
        expect(page).to have_css('strong', text: '.pdf, .doc, .docx, .jpg, .jpeg, .png')
        expect(page).not_to have_text('document texte')
      end
    end
  end
end
