# frozen_string_literal: true

describe TypesDeChampEditor::TypeDeChampSelectorComponent, type: :component do
  let(:routing_rules_stable_ids) { [] }
  let(:referentiel_urls_stable_ids) { [] }
  let(:ineligibilite_rules_used?) { false }
  let(:tdc) { procedure.draft_revision.type_de_champs.first }
  let(:type_de_champ) { tdc }
  let(:form) { ActionView::Helpers::FormBuilder.new(:type_de_champ, type_de_champ, vc_test_controller.view_context, {}) }
  let(:props) { JSON.parse(page.find('react-component')['props']) }
  let(:items) { props['sections'].flat_map { it['items'] } }
  let(:values) { items.map { it['value'] } }

  before do
    allow_any_instance_of(Procedure).to receive(:stable_ids_used_by_routing_rules).and_return(routing_rules_stable_ids)
    allow_any_instance_of(Procedure).to receive(:stable_ids_used_by_referentiel_urls).and_return(referentiel_urls_stable_ids)
    allow_any_instance_of(TypeDeChamp).to receive(:used_by_ineligibilite_rules?).and_return(ineligibilite_rules_used?)
    render_inline(described_class.new(type_de_champ:, form:))
  end

  describe 'the menu of a plain field' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :text }]) }

    it 'lists the types by category, in the editor order, each with an icon' do
      expect(props['sections'].map { it['label'] }).to eq([
        'Structure du formulaire', 'Champs standards', 'Choix', 'Identification et coordonnées', 'Localisation', 'Champs automatisés FranceConnect', 'Référentiel',
      ])
      expect(props['sections'].first['items'].map { it['label'] }).to eq(['Titre de section', 'Explication'])
      expect(props['sections'].second['items'].map { it['value'] }).to start_with('text', 'textarea', 'numeric', 'formatted')
      expect(items.map { it['icon'] }).to all(start_with('fr-icon-'))
    end

    it 'binds the select to the form field, labelled and enabled' do
      expect(props['name']).to eq('type_de_champ[type_champ]')
      expect(props['value']).to eq('text')
      expect(props['disabledKeys']).to be_empty
      expect(props['isDisabled']).to be(false)
      expect(page).to have_css("label[for=\"#{ActionView::RecordIdentifier.dom_id(tdc, :type_champ)}\"]", text: 'Type de champ')
      expect(page).not_to have_text('Aucun type de champ autorisé')
    end
  end

  describe 'the « Nombre » entry' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: type_champ }]) }
    let(:type_champ) { :text }

    it 'stands for both the integer and the decimal types' do
      expect(values.count('numeric')).to eq(1)
      expect(values).not_to include('integer_number', 'decimal_number')
      expect(items.find { it['value'] == 'numeric' }['label']).to eq('Nombre')
    end

    context 'on an integer field' do
      let(:type_champ) { :integer_number }

      it { expect(props['value']).to eq('numeric') }
    end

    context 'on a decimal field' do
      let(:type_champ) { :decimal_number }

      it { expect(props['value']).to eq('numeric') }
    end
  end

  describe 'the « Date » entry' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: type_champ }]) }
    let(:type_champ) { :text }

    it 'stands for both the date and the datetime types' do
      expect(values.count('temporal')).to eq(1)
      expect(values).not_to include('date', 'datetime')
      expect(items.find { it['value'] == 'temporal' }['label']).to eq('Date')
    end

    context 'on a date field' do
      let(:type_champ) { :date }

      it { expect(props['value']).to eq('temporal') }
    end

    context 'on a datetime field' do
      let(:type_champ) { :datetime }

      it { expect(props['value']).to eq('temporal') }
    end
  end

  describe 'the dossier_link type' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :dossier_link }]) }

    it 'names the instance, so it does not read as a link to any dossier out there' do
      expect(items.find { it['value'] == 'dossier_link' }['label']).to eq("Lien vers un autre dossier #{APPLICATION_NAME}")
    end
  end

  describe 'a type behind a disabled feature flag' do
    let(:procedure) { create(:procedure, private_type_de_champs: [{ type: :text }]) }
    let(:type_de_champ) { procedure.draft_revision.private_root_type_de_champs.first }

    it { expect(values).not_to include('engagement_juridique') }
  end

  describe 'public-only and private-only types' do
    let(:procedure) do
      create(:procedure, public_type_de_champs: [{ type: :text }], private_type_de_champs: [{ type: :text }])
        .tap { Flipper.enable_actor(:engagement_juridique_type_de_champ, _1) }
    end

    context 'on a public field' do
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }

      it do
        expect(values).to include('quotient_familial')
        expect(values).not_to include('engagement_juridique')
      end
    end

    context 'on a private field' do
      let(:type_de_champ) { procedure.draft_revision.private_root_type_de_champs.first }

      it do
        expect(values).to include('engagement_juridique')
        expect(values).not_to include('quotient_familial')
      end
    end

    context 'on a field inside a repetition' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :repetition, children: [{ type: :text }] }]) }
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first.children.first }

      it { expect(values).not_to include('quotient_familial', 'repetition') }
    end
  end

  describe 'a field used by rules' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :drop_down_list, libelle: 'Votre ville', options: ['Paris', 'Lyon'] }]) }

    context 'routing rules' do
      let(:routing_rules_stable_ids) { [tdc.stable_id] }

      it 'locks the menu and says why' do
        expect(props['isDisabled']).to be(true)
        expect(page).to have_text(I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_routing_rules", type_de_champ: 'Votre ville'))
        expect(page).not_to have_text('Aucun type de champ autorisé pour transformer ce champ')
      end
    end

    context 'reference dataset url' do
      let(:referentiel_urls_stable_ids) { [tdc.stable_id] }

      it 'locks the menu and says why' do
        expect(props['isDisabled']).to be(true)
        expect(page).to have_text(I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_referentiel_urls", type_de_champ: 'Votre ville'))
      end
    end

    context 'eligibility rules' do
      let(:ineligibilite_rules_used?) { true }

      it 'locks the menu and says why' do
        expect(props['isDisabled']).to be(true)
        expect(page).to have_text(I18n.t("activerecord.errors.type_de_champ.locked.update.used_by_ineligibilite_rules", type_de_champ: 'Votre ville'))
      end
    end
  end

  describe 'a field of a published procedure' do
    let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :date }]) }

    it 'greys out the types the field cannot be converted to' do
      expect(props['isDisabled']).to be(false)
      expect(props['disabledKeys']).to include('numeric', 'drop_down_list')
      expect(props['disabledKeys']).not_to include('temporal', 'text')
    end

    context 'when the field can become a number' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :text }]) }

      it 'keeps the « Nombre » entry available' do
        expect(props['disabledKeys']).not_to include('numeric')
      end
    end

    context 'when no conversion is allowed' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :piece_justificative }]) }

      it 'locks the menu' do
        expect(props['isDisabled']).to be(true)
        expect(page).to have_text('Aucun type de champ autorisé pour transformer ce champ')
      end
    end
  end

  describe 'the types a published type converts to' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :text }]) }

    it 'contains expected conversions' do
      expect(RevisionEditConcern::CASTABLE_TYPE_CHAMPS).to include(
        "checkbox" => ["yes_no", "text", "textarea", "formatted"],
        "civilite" => ["text", "textarea", "formatted"],
        "communes" => ["text", "textarea", "formatted"],
        "date" => ["datetime", "text", "textarea", "formatted"],
        "datetime" => ["date", "text", "textarea", "formatted"],
        "decimal_number" => ["integer_number", "text", "textarea", "formatted"],
        "drop_down_list" => ["multiple_drop_down_list", "text", "textarea", "formatted", "pre_rempli"],
        "email" => ["text", "textarea", "formatted"],
        "formatted" => ["textarea", "text", "email", "phone", "pre_rempli"],
        "integer_number" => ["decimal_number", "text", "textarea", "formatted"],
        "multiple_drop_down_list" => ["drop_down_list", "text", "textarea", "formatted"],
        "phone" => ["text", "textarea", "formatted"],
        "pre_rempli" => ["text", "textarea", "formatted", "drop_down_list"],
        "text" => ["textarea", "formatted", "email", "phone", "decimal_number", "integer_number", "pre_rempli"],
        "textarea" => ["text", "formatted", "pre_rempli"],
        "yes_no" => ["checkbox", "text", "textarea", "formatted"]
      )
    end
  end
end
