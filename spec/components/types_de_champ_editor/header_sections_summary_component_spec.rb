# frozen_string_literal: true

describe TypesDeChampEditor::HeaderSectionsSummaryComponent, type: :component do
  let(:procedure) { create(:procedure, public_type_de_champs:, private_type_de_champs: [{ type: :text, libelle: 'Avis' }]) }
  let(:public_type_de_champs) do
    [
      { type: :text, libelle: 'Nom' },
      { type: :header_section, level: 1, libelle: 'Identité' },
      { type: :header_section, level: 2, libelle: 'État civil' },
      { type: :repetition, libelle: 'Enfants', children: [{ type: :header_section, level: 1, libelle: 'Scolarité' }, { type: :text, libelle: 'École' }] },
      { type: :header_section, level: 1, libelle: 'Projet' },
    ]
  end
  let(:is_private) { false }

  subject(:summary) { render_inline(described_class.new(procedure:, is_private:)) }

  def type_de_champ(libelle) = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }

  # the links of a list as { text => the ones of the list under it }
  def outline(list = summary.at_css('nav > ul'))
    list.xpath('./li').to_h { [it.at_xpath('./a').text, it.at_xpath('./ul')&.then { |nested| outline(nested) } || {}] }
  end

  it 'lists the header sections under their number, the repetitions and what each one holds' do
    expect(summary).to have_css('#summary.fr-col-md-3 nav.fr-sidemenu[aria-label="Sommaire"]')
    expect(outline).to eq({
      '1. Identité' => { '1.1. État civil' => { 'Enfants' => { 'Scolarité' => {} } } },
      '2. Projet' => {},
    })
    expect(summary).to have_link('1.1. État civil', href: "#type_de_champ_editor_type_de_champ_#{type_de_champ('État civil').stable_id}")
    expect(summary).to have_link('Enfants', href: "#type_de_champ_editor_type_de_champ_#{type_de_champ('Enfants').stable_id}")
  end

  context 'with neither a header section nor a repetition' do
    let(:is_private) { true }

    it 'leaves the room to the editor' do
      expect(summary).to have_css('#summary:not(.fr-col-md-3)')
      expect(summary).to have_no_css('nav')
    end
  end
end
