# frozen_string_literal: true

describe TypesDeChampEditor::NodeComponent, type: :component do
  let(:procedure) { create(:procedure, public_type_de_champs:) }
  let(:public_type_de_champs) { [{ type: :text, libelle: 'Votre nom' }] }
  let(:draft) { procedure.draft_revision }
  let(:type_de_champ) { draft.public_type_de_champs.first }

  subject(:node) { with_controller_class(Administrateurs::TypesDeChampController) { render_inline(described_class.new(type_de_champ:)) } }

  def id(libelle) = draft.type_de_champs.find { it.libelle == libelle }.stable_id

  it 'is the card of the type de champ, and the button adding one after it' do
    expect(node).to have_css("li#type_de_champ_editor_type_de_champ_#{type_de_champ.stable_id} > .type-de-champ-card > .type-de-champ-card__face")
    expect(node).to have_css('li > .type-de-champ-card > .type-de-champ-card__footer')
    expect(node).to have_no_css('.type-de-champ-card__children')
    expect(node).to have_css("li > .type-de-champ-add-button input[name='type_de_champ[after_stable_id]'][value='#{type_de_champ.stable_id}']", visible: :all)
  end

  context 'with a header section' do
    let(:public_type_de_champs) do
      [{ type: :header_section, libelle: 'Identité', children: [{ libelle: 'Nom' }, { type: :header_section, libelle: 'Naissance', children: [{ libelle: 'Date' }] }] }]
    end

    it 'lists the cards of what the header section holds after its card, at any level' do
      expect(node).to have_css("li.type-header-section > .type-de-champ-card + .type-de-champ-item__children ul#types_de_champ_editor_block_type_de_champ_#{type_de_champ.stable_id} > li", count: 2)
      expect(node).to have_css("li#type_de_champ_editor_type_de_champ_#{type_de_champ.stable_id} > .type-de-champ-card > .type-de-champ-card__face + .type-de-champ-card__footer")
      expect(node).to have_css("#type_de_champ_editor_type_de_champ_#{id('Naissance')} > .type-de-champ-card + .type-de-champ-item__children #type_de_champ_editor_type_de_champ_#{id('Date')}")
      expect(node).to have_no_css('.type-de-champ-card__children')
      # where each ends, with its level
      expect(node).to have_css("##{"children_type_de_champ_#{id('Naissance')}"} + .type-de-champ-item__end", text: /\A\s*2\s+Fin de la section de niveau 2\s*\z/)
      expect(node).to have_css("##{"children_type_de_champ_#{type_de_champ.stable_id}"} + .type-de-champ-item__end", text: 'Fin de la section de niveau 1')
      # a header section is no block of its own: the places are the ones of the form
      expect(node).to have_no_css('[data-select-champ-position-template-target=template]', visible: :all)
    end

    it 'folds them, counted with what its header sections hold' do
      content_id = "children_type_de_champ_#{type_de_champ.stable_id}"

      expect(node).to have_css("##{content_id}[data-expand-target='content'] .type-de-champ-card", text: 'Nom')
      expect(node).to have_css("button[aria-expanded='true'][aria-controls='#{content_id}']", text: /Contenu de la section\s+« Identité »/)
      expect(node).to have_css("#children_count_type_de_champ_#{type_de_champ.stable_id}", text: '3 champs')
      expect(node).to have_css("#children_count_type_de_champ_#{id('Naissance')}", text: '1 champ')
    end

    it 'adds a type de champ in it while it is empty, after its types de champ otherwise' do
      expect(node).to have_css("#type_de_champ_add_button_type_de_champ_#{type_de_champ.stable_id}.hidden input[name='type_de_champ[parent_stable_id]'][value='#{type_de_champ.stable_id}']", visible: :all)
      expect(node).to have_css("#type_de_champ_editor_type_de_champ_#{id('Date')} > .type-de-champ-add-button input[name='type_de_champ[after_stable_id]'][value='#{id('Date')}']", visible: :all)
    end

    context 'holding nothing' do
      let(:public_type_de_champs) { [{ type: :header_section, libelle: 'Identité', children: [] }] }

      it do
        expect(node).to have_css('.type-de-champ-card__count', text: 'Aucun champ')
        expect(node).to have_css("#type_de_champ_add_button_type_de_champ_#{type_de_champ.stable_id}:not(.hidden)")
      end
    end
  end

  context 'with a repetition' do
    let(:public_type_de_champs) { [{ type: :repetition, libelle: 'Enfants', children: [{ type: :text, libelle: 'Prénom' }] }] }

    it 'holds and folds the cards of its types de champ, with the places they move to' do
      content_id = "children_type_de_champ_#{type_de_champ.stable_id}"

      expect(node).to have_css("##{content_id}[data-expand-target='content'] .type-de-champ-card", text: 'Prénom')
      expect(node).to have_css("button[aria-expanded='true'][aria-controls='#{content_id}']", text: /Contenu du bloc\s+« Enfants »/)
      expect(node).to have_css('.type-de-champ-card__count', text: '1 champ')
      expect(node).to have_css(".type-de-champ-card__children[data-controller~='select-champ-position-template'] [data-select-champ-position-template-target=template] option", count: 2, visible: :all)
    end

    context 'holding header sections' do
      let(:public_type_de_champs) do
        [{ type: :repetition, libelle: 'Enfants', children: [{ type: :header_section, libelle: 'État civil', children: [{ libelle: 'Prénom' }] }] }]
      end

      it 'holds them in its card, what they hold after theirs' do
        expect(node).to have_css(".type-de-champ-card > .type-de-champ-card__children #type_de_champ_editor_type_de_champ_#{id('État civil')} > .type-de-champ-card + .type-de-champ-item__children #type_de_champ_editor_type_de_champ_#{id('Prénom')}")
      end
    end
  end
end
