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

  it 'renders the legend, the content and a select-all checkbox' do
    render_inline(component.with_content('Une notice'))

    expect(page).to have_css('fieldset#champs-publics-fieldset[data-controller="checkbox-select-all"] > legend', text: 'Champs publics')
    expect(page).to have_text('Une notice')
    expect(page).to have_unchecked_field('Tout sélectionner', id: 'champs-publics-select-all')
  end

  it 'groups the columns of a champ exported in several columns' do
    expect(page).to have_css('.fieldset-bordered .fr-checkbox-group', minimum: 2)
    expect(page).to have_css('.fr-px-4w > .fr-checkbox-group', text: 'Ca va ?')
    expect(page).to have_no_css('.fieldset-bordered', text: 'Ca va ?')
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

    it 'renders a heading per section, spaced from the previous one' do
      expect(page).to have_css('div.fr-text--bold[class="fr-fieldset__element fr-text--bold fr-px-4w"]', exact_text: 'Première partie')
      expect(page).to have_css('div.fr-text--bold.fr-pt-1w', exact_text: 'Seconde partie')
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
end
