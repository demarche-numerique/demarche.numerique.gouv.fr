# frozen_string_literal: true

describe TypesDeChampEditor::InheritedConditionsComponent, type: :component do
  include Logic

  let(:with_children) { ds_eq(champ_value(1), constant(true)) }
  let(:procedure) do
    create(:procedure, **procedure_options, public_type_de_champs: [
      { type: :yes_no, libelle: 'Des enfants ?', stable_id: 1 },
      { type: :header_section, level: 1, libelle: 'Enfants à charge', stable_id: 10, condition: with_children },
      { type: :header_section, level: 2, libelle: 'Scolarité', stable_id: 11 },
      { type: :repetition, libelle: 'Écoles', stable_id: 12, condition: ds_not_eq(champ_value(1), constant(false)), children: [{ type: :text, libelle: 'Nom', stable_id: 13 }] },
    ])
  end
  let(:procedure_options) { {} }
  let(:stable_id) { 13 }
  let(:type_de_champ) { procedure.draft_revision.type_de_champs.find { it.stable_id == stable_id } }

  subject(:conditions) { render_inline(described_class.new(type_de_champ:)) }

  def items = conditions.css('li').map { it.text.squish }

  it 'lists the conditions of what holds the type de champ, outermost first' do
    expect(conditions).to have_text('Conditions héritées')
    expect(items).to eq([
      'Titre de section Enfants à charge : (Des enfants ? == Oui)',
      'Bloc répétable Écoles : (Des enfants ? != Non)',
    ])
  end

  it 'links each to the condition of the parent, in the drawer' do
    link = conditions.at_css('a', text: 'Enfants à charge')

    expect(link['href']).to eq("/admin/procedures/#{procedure.id}/champs?properties=10&tab=condition")
    expect(link['data-action']).to eq('type-de-champ-drawer#show')
    expect(link['data-turbo-frame']).to eq('_top')
  end

  context 'with a header section of the section' do
    let(:stable_id) { 11 }

    it { expect(items).to eq(['Titre de section Enfants à charge : (Des enfants ? == Oui)']) }
  end

  context 'with nothing conditioned holding it' do
    let(:stable_id) { 10 }

    it { expect(conditions.to_html).to be_empty }
  end

  context 'with a header section standing in for the title of its section' do
    let(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :yes_no, libelle: 'Des enfants ?', stable_id: 1 },
        { type: :header_section, level: 1, libelle: 'Sans enfant', stable_id: 10, condition: ds_eq(champ_value(1), constant(false)) },
        { type: :header_section, level: 1, libelle: 'Enfants à charge', stable_id: 11, condition: with_children },
        { type: :text, libelle: 'Nom', stable_id: 13 },
      ])
    end

    it 'lists its condition with the one of the section' do
      expect(items).to eq([
        'Titre de section Enfants à charge : (Des enfants ? == Oui) ou le titre de section Sans enfant, qui le remplace : (Des enfants ? == Non)',
      ])
    end
  end

  context 'on a procedure where the condition of a header section hides its title only' do
    let(:procedure_options) { { section_conditions_enabled: false } }

    it 'lists the one of its repetition only' do
      expect(items).to eq(['Bloc répétable Écoles : (Des enfants ? != Non)'])
    end
  end
end
