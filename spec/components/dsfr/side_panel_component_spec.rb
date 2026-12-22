# frozen_string_literal: true

require "rails_helper"

RSpec.describe Dsfr::SidePanelComponent, type: :component do
  let(:options) { {} }
  let(:with_title) { true }
  let(:modal_html) { rendered_content }

  before do
    render_inline(described_class.new(id: 'my-panel', **options)) do |panel|
      panel.with_title { 'Mon titre' } if with_title
      'Mon contenu'
    end
  end

  it_behaves_like 'a labelled DSFR modal', 'my-panel'

  it 'renders a DSFR modal docked as a small panel, with a typed close button' do
    expect(page).to have_css('dialog#my-panel.fr-modal.side-panel.side-panel--sm[role="dialog"] .fr-col-12.fr-col-md-4.side-panel__column .fr-modal__body')
    expect(page).to have_button('Fermer', type: 'button')
    expect(page).to have_css('button.fr-btn--close[aria-controls="my-panel"]')
    expect(page).to have_css('.fr-modal__content', text: 'Mon contenu')
  end

  context 'with a size' do
    let(:options) { { size: :lg } }

    it { expect(page).to have_css('dialog.side-panel--lg .fr-col-12.side-panel__column') }
  end

  context 'with an unknown size' do
    it 'raises' do
      expect { described_class.new(id: 'my-panel', size: :xl) }.to raise_error(ArgumentError)
    end
  end

  context 'with extra attributes' do
    let(:options) { { class: 'my-class', data: { controller: 'my-controller' } } }

    it { expect(page).to have_css('dialog.fr-modal.side-panel.my-class[data-controller="my-controller"]') }
  end

  context 'without a title' do
    let(:with_title) { false }

    it 'leaves the title to the content' do
      expect(page).to have_no_css('h2')
      expect(page).to have_css('dialog[aria-labelledby="my-panel-title"]')
    end
  end
end
