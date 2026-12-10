# frozen_string_literal: true

RSpec.describe ExpandableErrorList, type: :component do
  subject { render_inline(described_class.new(errors:)) }

  let(:error_descriptor) { Data.define(:anchor, :label, :error_message) }
  let(:errors) { (1..count).map { error_descriptor.new("#champ-#{it}", "Champ #{it}", "doit être rempli") } }

  context 'with three errors or fewer' do
    let(:count) { 3 }

    it 'lists every error with a link to its anchor, without the show more button' do
      expect(subject).to have_css('ul#head-errors.fr-mb-0 > li', count: 3)
      expect(subject).to have_css('li', text: /Champ 1\s+doit être rempli/)
      expect(subject).to have_link('Champ 3', href: '#champ-3', class: 'error-anchor')
      expect(subject).not_to have_button
      expect(subject).not_to have_css('#tail-errors')
    end
  end

  context 'with more than three errors' do
    let(:count) { 5 }

    it 'collapses the errors beyond the third behind a show more button' do
      expect(subject).to have_css('ul#head-errors > li', count: 3)
      expect(subject).to have_css('button.fr-mt-0.fr-btn.fr-btn--sm.fr-btn--tertiary-no-outline[type="button"][aria-controls="tail-errors"][aria-expanded="false"]', text: 'Afficher toutes les erreurs')
      expect(subject).to have_css('ul#tail-errors.fr-collapse.fr-mt-0 > li', count: 2)
      expect(subject).to have_link('Champ 5', href: '#champ-5', class: 'error-anchor')
      expect(subject).to have_css('#tail-errors li', text: /Champ 4\s+doit être rempli/)
    end
  end
end
