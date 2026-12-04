# frozen_string_literal: true

describe TypesDeChampEditor::SelectChampTemplatePositionComponent, type: :component do
  # a, s1 [b, s2 [c]], r [r1, rs [r2]], d
  let(:procedure) do
    create(:procedure, public_type_de_champs: [
      { libelle: 'a' },
      { type: :header_section, libelle: 's1', children: [{ libelle: 'b' }, { type: :header_section, libelle: 's2', children: [{ libelle: 'c' }] }] },
      { type: :repetition, libelle: 'r', children: [{ libelle: 'r1' }, { type: :header_section, libelle: 'rs', children: [{ libelle: 'r2' }] }] },
      { libelle: 'd' },
    ], private_type_de_champs: [{ libelle: 'p' }])
  end
  let(:draft) { procedure.draft_revision }
  let(:block) { draft }
  let(:options) { {} }

  subject(:template) { render_inline(described_class.new(block:, **options)) }

  def id(libelle) = draft.type_de_champs.find { it.libelle == libelle }.stable_id

  # [label, place, kind, room, the libellés it is within]
  def places
    libelles = draft.type_de_champs.to_h { [it.stable_id.to_s, it.libelle] }

    template.css('option').map { [it.text, it['value'].sub(/\d+/) { |stable_id| libelles.fetch(stable_id) }, it['data-kind'], it['data-room'].to_i, it['data-within'].split.map { |stable_id| libelles.fetch(stable_id) }] }
  end

  it 'lists the places of the form in document order: first of it and of its header sections, after each type de champ' do
    expect(template).to have_css("#types_de_champ_editor_select_champ_template_procedure_revision_#{draft.id}[hidden][data-select-champ-position-template-target=template]", visible: :all)
    expect(places).to eq([
      ['Au début', 'first', 'first', 3, []],
      ['1 - a', 'after:a', 'champ', 3, ['a']],
      ['2 - 1. s1', 'after:s1', 'section', 3, ['s1']],
      ["— Au début de «\u00a01. s1\u00a0»", 'first:s1', 'first', 2, ['s1']],
      ['— 3 - b', 'after:b', 'champ', 2, ['s1', 'b']],
      ['— 4 - 1.1. s2', 'after:s2', 'section', 2, ['s1', 's2']],
      ["— — Au début de «\u00a01.1. s2\u00a0»", 'first:s2', 'first', 1, ['s1', 's2']],
      ['— — 5 - c', 'after:c', 'champ', 1, ['s1', 's2', 'c']],
      ['6 - r', 'after:r', 'champ', 3, ['r']],
      ['7 - d', 'after:d', 'champ', 3, ['d']],
    ])
  end

  context 'for the annotations' do
    let(:options) { { is_annotation: true } }

    it { expect(places.map(&:second)).to eq(['first', 'after:p']) }
  end

  context 'for a repetition' do
    let(:block) { draft.type_de_champs.find { it.libelle == 'r' } }

    it 'lists the places of what it holds, numbered and nested from there, its header sections without a number' do
      expect(template).to have_css("#types_de_champ_editor_select_champ_template_type_de_champ_#{id('r')}", visible: :all)
      expect(places).to eq([
        ['Au début', 'first', 'first', 3, []],
        ['1 - r1', 'after:r1', 'champ', 3, ['r1']],
        ['2 - rs', 'after:rs', 'section', 3, ['rs']],
        ["— Au début de «\u00a0rs\u00a0»", 'first:rs', 'first', 2, ['rs']],
        ['— 3 - r2', 'after:r2', 'champ', 2, ['rs', 'r2']],
      ])
    end
  end
end
