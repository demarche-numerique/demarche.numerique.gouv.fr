# frozen_string_literal: true

describe TypesDeChampEditor::PreviewComponent, type: :component do
  let(:procedure) { create(:procedure, public_type_de_champs: [type_de_champ_attributes]) }
  let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }

  subject(:preview) { render_inline(described_class.new(type_de_champ:)) }

  context 'with a mandatory text' do
    let(:type_de_champ_attributes) { { type: :text, libelle: 'Votre nom', description: 'Tel qu’à l’état civil', mandatory: true } }

    it 'outlines an input no one can fill, under the libelle and the description' do
      expect(preview).to have_css('.type-de-champ-preview--input .type-de-champ-preview__libelle', text: 'Votre nom')
      expect(preview).to have_css('.type-de-champ-preview__libelle .fr-sr-only', text: 'obligatoire')
      expect(preview).to have_css('.type-de-champ-preview__description', exact_text: 'Tel qu’à l’état civil')
      expect(preview).to have_css('.type-de-champ-preview__input[aria-hidden="true"]')
      expect(preview).to have_no_css('input, textarea, select')
    end
  end

  context 'without a libelle' do
    let(:type_de_champ_attributes) { { type: :text, libelle: nil, mandatory: false } }

    before { type_de_champ.update_column(:libelle, nil) }

    it 'says so' do
      expect(preview).to have_css('.type-de-champ-preview__placeholder', text: 'Sans libellé')
      expect(preview).to have_no_css('.fr-sr-only', text: 'obligatoire')
    end
  end

  context 'with a header section' do
    let(:type_de_champ_attributes) { { type: :header_section, libelle: 'Identité' } }

    it { expect(preview).to have_css('.type-de-champ-preview--title .type-de-champ-preview__title.fr-h3', text: 'Identité') }

    context 'held by another one' do
      let(:type_de_champ_attributes) { { type: :header_section, libelle: 'Formulaire', children: [{ type: :header_section, libelle: 'Identité' }] } }
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.second }

      it { expect(preview).to have_css('.type-de-champ-preview__title.fr-h4', text: 'Identité') }
    end

    context 'held by two' do
      let(:type_de_champ_attributes) { { type: :header_section, libelle: 'Formulaire', children: [{ type: :header_section, libelle: 'Vous', children: [{ type: :header_section, libelle: 'Identité' }] }] } }
      let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.third }

      it { expect(preview).to have_css('.type-de-champ-preview__title.fr-h6', text: 'Identité') }
    end
  end

  context 'among header sections' do
    let(:procedure) { create(:procedure, public_type_de_champs:) }
    let(:last_libelle) { 'Projet' }
    let(:public_type_de_champs) do
      [
        { type: :header_section, level: 1, libelle: 'Identité' },
        { type: :header_section, level: 2, libelle: 'État civil' },
        { type: :repetition, libelle: 'Enfants', children: [{ type: :header_section, level: 1, libelle: 'Enfant' }] },
        { type: :header_section, level: 1, libelle: last_libelle },
      ]
    end

    def title_of(libelle)
      type_de_champ = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }

      render_inline(described_class.new(type_de_champ:)).css('.type-de-champ-preview__title').text
    end

    it 'numbers each one as the form does, but in a repetition' do
      expect(title_of('Identité')).to eq('1. Identité')
      expect(title_of('État civil')).to eq('1.1. État civil')
      expect(title_of('Projet')).to eq('2. Projet')
      expect(title_of('Enfant')).to eq('Enfant')
    end

    context 'when one of them starts with a number of its own' do
      let(:last_libelle) { '2 - Projet' }

      it 'numbers none' do
        expect(title_of('Identité')).to eq('Identité')
        expect(title_of('État civil')).to eq('État civil')
        expect(title_of('2 - Projet')).to eq('2 - Projet')
      end
    end
  end

  context 'with a short shape' do
    let(:type_de_champ_attributes) { { type: :date } }

    it { expect(preview).to have_css('.type-de-champ-preview--short-input .type-de-champ-preview__input') }
  end

  context 'with a handful of single choices' do
    let(:type_de_champ_attributes) { { type: :drop_down_list, options: ['Paris', 'Lyon', :other] } }

    it 'lists them as radios, the other one last' do
      expect(preview.css('.type-de-champ-preview__choices--radio li').map(&:text)).to eq(['Paris', 'Lyon', 'Autre'])
    end
  end

  context 'with a handful of multiple choices' do
    let(:type_de_champ_attributes) { { type: :multiple_drop_down_list, options: ['Paris', 'Lyon'] } }

    it { expect(preview.css('.type-de-champ-preview__choices--checkbox li').map(&:text)).to eq(['Paris', 'Lyon']) }
  end

  context 'with as many choices as the usager gets as radios, and the other one' do
    let(:type_de_champ_attributes) { { type: :drop_down_list, options: [*('a'..'e'), :other] } }

    it 'lists them as radios still: the other one comes on top' do
      expect(preview.css('.type-de-champ-preview__choices--radio li').map(&:text)).to eq([*('a'..'e'), 'Autre'])
    end
  end

  context 'with more choices than the usager gets as radios' do
    let(:type_de_champ_attributes) { { type: :drop_down_list, options: ('a'..'f').to_a } }

    it 'outlines a menu' do
      expect(preview).to have_css('.type-de-champ-preview__input--select')
      expect(preview).to have_css('.fr-sr-only', text: '6 options dans un menu déroulant')
      expect(preview).to have_no_css('.type-de-champ-preview__choices')
    end
  end

  context 'with the choices of a reference dataset' do
    let(:referentiel) { create(:csv_referentiel, :with_items) }
    let(:type_de_champ_attributes) { { type: :drop_down_list, drop_down_mode: 'advanced', referentiel: } }

    it { expect(preview.css('.type-de-champ-preview__choices--radio li').map(&:text)).to eq(['fromage', 'dessert', 'fruit']) }

    context 'past what the usager gets as radios' do
      before { 3.times { create(:referentiel_item, referentiel:, data: { row: { 'option' => "plat #{it}" } }) } }

      it 'outlines a menu, its items counted without being read' do
        expect(ReferentielItem).not_to receive(:instantiate)

        expect(preview).to have_css('.type-de-champ-preview__input--select')
        expect(preview).to have_css('.fr-sr-only', text: '6 options dans un menu déroulant')
      end
    end
  end

  context 'with a yes or no' do
    let(:type_de_champ_attributes) { { type: :yes_no } }

    it { expect(preview.css('.type-de-champ-preview__choices--radio li').map(&:text)).to eq(['Oui', 'Non']) }
  end

  context 'with a piece justificative' do
    let(:type_de_champ_attributes) { { type: :piece_justificative } }

    it { expect(preview).to have_css('.type-de-champ-preview__file') }
  end
end
