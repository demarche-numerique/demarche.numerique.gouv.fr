# frozen_string_literal: true

RSpec.describe Manager::DossierChampRowComponent, type: :component do
  include Logic

  let(:procedure) do
    create(:procedure, :published, public_type_de_champs: [
      { type: :text, libelle: 'Nom', mandatory: true },
      { type: :text, libelle: 'Surnom', mandatory: false, condition: ds_eq(constant(true), constant(false)) },
      { type: :repetition, libelle: 'Enfants', mandatory: false, children: [{ type: :text, libelle: 'Prénom', mandatory: false }] },
    ])
  end
  let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }

  subject(:html) do
    render_inline(described_class.with_collection(dossier.public_root_champs))
    rendered_content.squish.gsub(/\s*([<>])\s*/, '\\1').tr("'", '"')
  end

  it 'renders one row per champ, with a group header and nested rows per repetition row' do
    expect(html).to eq(
      '<tr><td class="cell-data">Nom<span class="mandatory">*</span></td>' \
      '<td class="cell-data">Texte court</td>' \
      '<td class="cell-data">🟢 rempli</td></tr>' \
      '<tr><td class="cell-data cell-disabled">Surnom</td>' \
      '<td class="cell-data cell-disabled">Texte court</td>' \
      '<td class="cell-data cell-disabled">masqué, conditionnel</td></tr>' \
      '<tr><td class="cell-data">Enfants</td>' \
      '<td class="cell-data">Bloc répétable</td>' \
      '<td class="cell-data">🟢 rempli</td>' \
      '<thead><tr><td class="cell-group-header" colspan="3">Bloc #1 « Enfants »</td></tr></thead>' \
      '<tr><td class="cell-data fr-pl-16v">Prénom</td>' \
      '<td class="cell-data">Texte court</td>' \
      '<td class="cell-data">🟢 rempli</td></tr>' \
      '<thead><tr><td class="cell-group-header" colspan="3">Bloc #2 « Enfants »</td></tr></thead>' \
      '<tr><td class="cell-data fr-pl-16v">Prénom</td>' \
      '<td class="cell-data">Texte court</td>' \
      '<td class="cell-data">🟢 rempli</td></tr></tr>'
    )
  end
end
