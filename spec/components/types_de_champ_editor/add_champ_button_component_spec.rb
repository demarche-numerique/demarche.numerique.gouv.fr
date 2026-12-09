# frozen_string_literal: true

describe TypesDeChampEditor::AddChampButtonComponent, type: :component do
  # a, s1 [s2 [s3 [b]]], r [r1, rs [r2]]
  let(:procedure) do
    create(:procedure, public_type_de_champs: [
      { libelle: 'a' },
      { type: :header_section, libelle: 's1', children: [{ type: :header_section, libelle: 's2', children: [{ type: :header_section, libelle: 's3', children: [{ libelle: 'b' }] }] }] },
      { type: :repetition, libelle: 'r', children: [{ libelle: 'r1' }, { type: :header_section, libelle: 'rs', children: [{ libelle: 'r2' }] }] },
    ], private_type_de_champs: [{ libelle: 'p' }])
  end
  let(:revision) { procedure.draft_revision }
  let(:place) { {} }

  subject(:menu) { with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(revision:, **place)) } }

  def tdc(libelle) = revision.type_de_champs.find { it.libelle == libelle }

  # the hidden fields of the place, and what its button tells the menu:
  # [leaves out a repetition, greys out these]
  def request_and_kind(**place)
    menu = with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(revision:, **place)) }
    button = menu.at_css('button')

    [menu.css('input[type=hidden][name^=type_de_champ]').to_h { [it['name'][/\[(\w+)\]/, 1], it['value']] }.compact_blank, [button['data-dropdown-menu-hidden']&.split&.include?('repetition'), button['data-dropdown-menu-disabled']]]
  end

  it 'is a button for the menu of the editor, in the form adding a type de champ at its place' do
    expect(menu).to have_css("form[action$='/types_de_champ'][method=post] > button[type=button][data-dropdown-menu=type-de-champ-add-menu][aria-haspopup=menu][aria-expanded=false]", text: "Ajouter un champ")
    # the menu fills in the type
    expect(menu).to have_css("form > input[type=hidden][name='type_de_champ[type_champ]']:not([value])", visible: :all)
  end

  it 'tells the place, and what the menu leaves out or greys out there' do
    expect(request_and_kind).to eq([{}, [nil, nil]])
    expect(request_and_kind(after: tdc('a'))).to eq([{ 'after_stable_id' => tdc('a').stable_id.to_s }, [nil, nil]])
    expect(request_and_kind(parent: tdc('s1'))).to eq([{ 'parent_stable_id' => tdc('s1').stable_id.to_s }, [nil, nil]])
    # a header section after the one of the third level, none within
    expect(request_and_kind(after: tdc('s3')).second).to eq([nil, nil])
    expect(request_and_kind(after: tdc('b')).second).to eq([nil, 'header_section'])
    expect(request_and_kind(parent: tdc('s3')).second).to eq([nil, 'header_section'])
    # a repetition counts its own levels
    expect(request_and_kind(after: tdc('r')).second).to eq([nil, nil])
    expect(request_and_kind(parent: tdc('r')).second).to eq([true, nil])
    expect(request_and_kind(after: tdc('r1')).second).to eq([true, nil])
    expect(request_and_kind(after: tdc('r2')).second).to eq([true, nil])
    # all a repetition does not hold
    hidden = with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(revision:, parent: tdc('r'))) }.at_css('button')['data-dropdown-menu-hidden'].split
    expect(hidden).to match_array(TypeDeChamp.type_champ_classes.reject(&:allowed_in_repetition?).map(&:menu_value).uniq)
    expect(hidden).not_to include('text', 'header_section')
  end

  context 'for the annotations' do
    let(:place) { { is_annotation: true } }

    it 'adds an annotation, named as one' do
      expect(menu).to have_button("Ajouter une annotation")
      expect(request_and_kind(is_annotation: true).first).to eq({ 'libelle' => 'Nouvelle annotation', 'private' => 'true' })
      expect(request_and_kind(is_annotation: true, after: tdc('p')).first).to eq({ 'libelle' => 'Nouvelle annotation', 'private' => 'true', 'after_stable_id' => tdc('p').stable_id.to_s })
    end
  end
end
