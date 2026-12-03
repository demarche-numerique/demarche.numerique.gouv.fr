# frozen_string_literal: true

describe TypesDeChampEditor::PropertiesComponent, type: :component do
  let(:procedure) { create(:procedure, public_type_de_champs:) }
  let(:public_type_de_champs) { [{ type: :text, libelle: 'Votre nom', mandatory: true }] }
  let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.last }
  let(:options) { {} }

  subject(:properties) { with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(type_de_champ:, **options)) } }

  def tabs = properties.css('[role=tab]').map { it.text.strip }

  it 'titles the drawer and edits what every type has' do
    expect(properties).to have_css("#properties_type_de_champ_#{type_de_champ.stable_id} h2#type-de-champ-drawer-title", text: "Propriétés du champ «\u00a0Texte court\u00a0»")
    expect(tabs).to eq(['Général'])

    # as many panels as tabs: the arrow keys of the tabs step through the panels
    expect(properties).to have_css("form[action$='/types_de_champ/#{type_de_champ.stable_id}'] [role=tabpanel]", count: 1, visible: :all)
    expect(properties).to have_css('label', text: 'Type de champ')
    expect(properties).to have_checked_field('Champ obligatoire')
    expect(properties).to have_field('Libellé du champ', with: 'Votre nom')
    expect(properties).to have_field('Description du champ (optionnel)')
  end

  context 'with a type that has options' do
    let(:public_type_de_champs) { [{ type: :textarea, libelle: 'Votre projet' }] }

    it 'edits them in their own tab' do
      expect(tabs).to eq(['Général', 'Options'])
      expect(properties).to have_css('[role=tabpanel]:not(.fr-tabs__panel--selected) select[name="type_de_champ[character_limit]"]', visible: :all)
    end
  end

  context 'with every type' do
    let(:public_type_de_champs) { TypeDeChamp.type_champs.keys.map { { type: it.to_sym, libelle: it } } }

    def options_tab_by_type
      procedure.draft_revision.public_root_type_de_champs.to_h do |type_de_champ|
        html = with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(type_de_champ:)) }
        panel = html.at_css("#properties_panel_options_type_de_champ_#{type_de_champ.stable_id}")

        [type_de_champ.type_champ, { tab: html.css('[role=tab]').any? { it.text.strip == 'Options' }, content: panel.present? && (panel.text.strip.present? || panel.css('input, select').any?) }]
      end
    end

    it 'shows the tab of the options for the types that have some, and for them only' do
      shown = options_tab_by_type.transform_values { it[:tab] }

      # what the template of the options renders, whatever the component says of the type
      allow_any_instance_of(TypesDeChampEditor::OptionsComponent).to receive(:render?).and_return(true)
      rendered = options_tab_by_type.transform_values { it[:content] }

      expect(shown).to eq(rendered)
      expect(shown).to include('text' => false, 'textarea' => true, 'referentiel' => true, 'ars' => true)
    end
  end

  context 'with a type de champ that can depend on another' do
    let(:public_type_de_champs) { [{ type: :yes_no, libelle: 'Majeur ?' }, { type: :text, libelle: 'Votre nom' }] }

    it 'edits its condition in its own tab, out of the form' do
      expect(tabs).to eq(['Général', 'Logique conditionnelle'])
      expect(properties).to have_css("[role=tabpanel] #condition_type_de_champ_#{type_de_champ.stable_id} form", visible: :all)
    end
  end

  context 'with a type de champ in a header section that depends on another' do
    include Logic

    let(:public_type_de_champs) do
      [
        { type: :yes_no, libelle: 'Majeur ?', stable_id: 1 },
        { type: :header_section, libelle: 'Majorité', condition: ds_eq(champ_value(1), constant(true)) },
        { type: :text, libelle: 'Votre nom' },
      ]
    end

    it 'says so before its own condition' do
      panel = properties.css('[role=tabpanel]').last

      expect(panel.element_children.map { it['id'] || it['class'] }).to eq(['type-de-champ-properties__inherited-conditions', "condition_type_de_champ_#{type_de_champ.stable_id}"])
      expect(panel).to have_link('Majorité')
    end
  end

  context 'with a header section' do
    let(:public_type_de_champs) { [{ type: :header_section, libelle: 'Identité' }] }

    it 'leaves out what it cannot have' do
      expect(properties).to have_no_field('Champ obligatoire')
      expect(properties).to have_no_field('Description du champ (optionnel)')
    end
  end

  context 'when an edit was refused' do
    let(:options) { { errors: 'Type verrouillé' } }

    it { expect(properties).to have_css('.fr-alert--error', text: 'Type verrouillé') }
  end
end
