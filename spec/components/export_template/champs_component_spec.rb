# frozen_string_literal: true

describe ExportTemplate::ChampsComponent, type: :component do
  let(:groupe_instructeur) { create(:groupe_instructeur, procedure:) }
  let(:export_template) { build(:export_template, kind: 'csv', groupe_instructeur:) }
  let(:procedure) { create(:procedure_with_dossiers, :published, public_type_de_champs:, for_individual:) }
  let(:for_individual) { true }
  let(:public_type_de_champs) do
    [
      { type: :text, libelle: "Ca va ?", mandatory: true, stable_id: 1 },
      { type: :communes, libelle: "Commune", mandatory: true, stable_id: 17 },
      { type: :siret, libelle: 'Siret', stable_id: 20 },
      { type: :repetition, mandatory: true, stable_id: 7, libelle: "Amis", children: [{ type: 'text', libelle: 'Prénom', stable_id: 8 }] },
    ]
  end
  let(:component) { described_class.new("Champs publics", export_template, procedure.aggregated_type_de_champs.public_root_type_de_champs) }
  before { render_inline(component).to_html }

  it 'renders champs within fieldset' do
    procedure
    expect(page).to have_unchecked_field "Ca va ?"
    expect(page).to have_unchecked_field "Commune"
    expect(page).to have_unchecked_field "Siret"
    expect(page).to have_unchecked_field "(Bloc répétable Amis) – Prénom"
  end

  context 'with header sections' do
    let(:public_type_de_champs) do
      [
        { type: :header_section, level: 2, libelle: 'Première partie' },
        { type: :text, libelle: 'a' },
        { type: :header_section, level: 3, libelle: 'Sous-partie' },
        { type: :text, libelle: 'b' },
        { type: :header_section, level: 1, libelle: 'Seconde partie' },
        { type: :text, libelle: 'c' },
      ]
    end

    it 'splits the champs on the ones at the top of the tree, whatever the level they declare' do
      sections = component.sections.map { [it[:libelle], it[:columns].flatten.map(&:libelle)] }

      expect(sections).to eq([['Première partie', ['a', 'b']], ['Seconde partie', ['c']]])
    end
  end

  context 'with a champ following a section outside of it' do
    let(:public_type_de_champs) do
      [
        { type: :header_section, libelle: 'Partie' },
        { type: :text, libelle: 'dedans' },
        { type: :text, libelle: 'après' },
      ]
    end

    let(:procedure) do
      create(:procedure, :published, public_type_de_champs:, for_individual:).tap do |procedure|
        revision = procedure.published_revision
        section, _, after = revision.public_flat_type_de_champs
        revision.update_columns(type_de_champ_tree: revision.type_de_champ_tree.move(after.stable_id, parent: :public, after: section.stable_id))
        procedure.reload
      end
    end

    it 'does not hold it in the section' do
      sections = component.sections.map { [it[:libelle], it[:columns].flatten.map(&:libelle)] }

      expect(sections).to eq([['Partie', ['dedans']], [nil, ['après']]])
    end
  end

  context 'when the template exports a raw column' do
    let(:column) { procedure.find_column(label: 'Commune – Département') }
    let(:export_template) { build(:export_template, kind: 'csv', groupe_instructeur:, exported_columns: [ExportedColumn.new(column:, libelle: 'Département', raw: true)]) }

    it 'keeps the flag in the value posted by its checkbox' do
      expect(JSON.parse(page.find_field('Département', exact: true, checked: true)[:value])).to include('raw' => true)
    end
  end
end
