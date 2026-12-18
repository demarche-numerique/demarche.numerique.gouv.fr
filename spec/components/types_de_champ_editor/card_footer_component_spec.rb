# frozen_string_literal: true

describe TypesDeChampEditor::CardFooterComponent, type: :component do
  # a, s [b, r [r1, r2]], c
  let(:procedure) do
    create(:procedure, public_type_de_champs: [
      { libelle: 'a' },
      { type: :header_section, libelle: 's', children: [{ libelle: 'b' }, { type: :repetition, libelle: 'r', children: [{ libelle: 'r1' }, { type: :explication, libelle: 'r2' }] }] },
      { libelle: 'c' },
    ])
  end
  let(:libelle) { 'a' }
  let(:type_de_champ) { procedure.draft_revision.type_de_champs.find { it.libelle == libelle } }
  let(:options) { {} }

  subject(:footer) { with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(type_de_champ:, **options)) } }

  def number_of(libelle)
    type_de_champ = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }

    with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(type_de_champ:)) }.at_css('.type-de-champ-card__position').text.squish
  end

  it 'moves, removes and opens the properties of the type de champ' do
    stable_id = type_de_champ.stable_id

    expect(footer).to have_css("#card_footer_type_de_champ_#{stable_id}.type-de-champ-card__footer")
    expect(footer).to have_css("form[action$='/types_de_champ/#{stable_id}/move_up'] button#move_up_type_de_champ_#{stable_id}", text: 'Déplacer le champ vers le haut')
    expect(footer).to have_css("form[action$='/types_de_champ/#{stable_id}/move_down'] button#move_down_type_de_champ_#{stable_id}", text: 'Déplacer le champ vers le bas')
    expect(footer).to have_css("form[action$='/types_de_champ/#{stable_id}/move'] select[name=place][aria-label='Déplacer le champ à une autre position']")
    expect(footer).to have_button('Supprimer')
    expect(footer).to have_css("button[aria-controls='type-de-champ-drawer'][data-type-de-champ-drawer-url-param$='/types_de_champ/#{stable_id}/edit']", text: /Propriétés\s+du champ « a »/)
    expect(footer).to have_no_css('[data-controller=autofocus]')
  end

  it 'numbers the types de champ of a block in one sequence, whatever the header sections' do
    expect(['a', 's', 'b', 'r', 'c'].map { number_of(it) }).to eq(['Position 1', 'Position 2', 'Position 3', 'Position 4', 'Position 5'])
    expect(['r1', 'r2'].map { number_of(it) }).to eq(['Position 1', 'Position 2'])
  end

  it 'names the move after what it moves' do
    names = ['a', 's', 'r', 'r2'].map do |libelle|
      type_de_champ = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }
      footer = with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(type_de_champ:)) }
      select = footer.at_css('select')

      [select.at_css('option').text, select['aria-label'], footer.at_css('.move-up')['title'], footer.at_css('.move-down').text]
    end

    expect(names).to eq([
      ['Déplacer le champ', 'Déplacer le champ à une autre position', 'Déplacer le champ vers le haut', 'Déplacer le champ vers le bas'],
      ['Déplacer la section', 'Déplacer la section à une autre position', 'Déplacer la section vers le haut', 'Déplacer la section vers le bas'],
      ['Déplacer le bloc', 'Déplacer le bloc à une autre position', 'Déplacer le bloc vers le haut', 'Déplacer le bloc vers le bas'],
      ['Déplacer l’explication', 'Déplacer l’explication à une autre position', 'Déplacer l’explication vers le haut', 'Déplacer l’explication vers le bas'],
    ])
  end

  context 'focused' do
    let(:options) { { focused: true } }

    it { expect(footer).to have_css("button[aria-controls='type-de-champ-drawer'][data-controller=autofocus]") }
  end

  describe 'the place it moves to' do
    def select_data(libelle)
      type_de_champ = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }
      select = with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(type_de_champ:)) }.at_css('select')

      select.to_h.slice('data-kind', 'data-height', 'data-current').values
    end

    def id(libelle) = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }.stable_id

    it 'tells what it is, the levels of header sections it brings along and where it sits' do
      expect(select_data('a')).to eq(['champ', '0', 'first'])
      expect(select_data('s')).to eq(['section', '1', "after:#{id('a')}"])
      expect(select_data('b')).to eq(['champ', '0', "first:#{id('s')}"])
      expect(select_data('r')).to eq(['champ', '0', "after:#{id('b')}"])
      expect(select_data('r1')).to eq(['champ', '0', 'first'])
    end
  end

  describe '.focus_after_move' do
    def tdc(libelle) = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }

    it 'is the button which moved it, or the one for the way back at the end of its list' do
      expect(described_class.focus_after_move(tdc('c'), :up)).to eq("move_up_type_de_champ_#{tdc('c').stable_id}")
      expect(described_class.focus_after_move(tdc('c'), :down)).to eq("move_up_type_de_champ_#{tdc('c').stable_id}")
      expect(described_class.focus_after_move(tdc('b'), :up)).to eq("move_down_type_de_champ_#{tdc('b').stable_id}")
    end
  end
end
