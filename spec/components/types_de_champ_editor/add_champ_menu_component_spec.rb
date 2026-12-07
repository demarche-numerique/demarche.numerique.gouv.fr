# frozen_string_literal: true

describe TypesDeChampEditor::AddChampMenuComponent, type: :component do
  let(:procedure) { create(:procedure) }
  let(:is_annotation) { false }

  subject(:props) do
    render_inline(described_class.new(procedure:, is_annotation:))

    JSON.parse(page.find('react-fragment > react-component[name=DropdownMenu]')['props'])
  end

  def values = props['sections'].flat_map { it['items'] }.map { it['value'] }

  it 'gives the menu the types of the form by category, as the properties of a type de champ list them' do
    expect(props['sections'].map { it['label'] }).to eq([
      'Structure du formulaire', 'Champs standards', 'Choix', 'Identification et coordonnées', 'Localisation', 'Champs automatisés FranceConnect', 'Référentiel',
    ])
    expect(props['sections'].first['items']).to eq([
      { 'value' => 'header_section', 'label' => 'Titre de section', 'icon' => TypesDeChamp::HeaderSectionTypeDeChamp.icon },
      { 'value' => 'explication', 'label' => 'Explication', 'icon' => TypesDeChamp::ExplicationTypeDeChamp.icon },
    ])
    # the numbers and the dates as one type each
    expect(values).to include('text', 'numeric', 'temporal', 'repetition')
    expect(values).not_to include('integer_number', 'date', 'engagement_juridique')
  end

  it 'tells what its buttons name, the field to fill in and how the search reads' do
    expect(props.except('sections')).to eq({
      'id' => 'type-de-champ-add-menu',
      'name' => 'type_de_champ[type_champ]',
      'searchLabel' => 'Rechercher un type de champ',
      'searchPlaceholder' => 'Rechercher',
      'emptyLabel' => 'Aucun type de champ ne correspond',
    })
  end

  context 'for the annotations' do
    let(:is_annotation) { true }

    it 'leaves out the types of the form only' do
      expect(values).to include('text')
      expect(values & TypeDeChamp.type_champ_classes.filter(&:public_only?).map(&:menu_value)).to be_empty
    end
  end
end
