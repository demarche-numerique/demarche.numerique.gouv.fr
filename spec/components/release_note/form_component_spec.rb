# frozen_string_literal: true

describe ReleaseNote::FormComponent, type: :component do
  subject { render_inline(described_class.new(release_note:)) }

  context 'with a new release note' do
    let(:release_note) { build(:release_note) }

    it 'renders the form fields without the persisted actions' do
      subject

      expect(page).to have_css('trix-editor')
      expect(page).to have_field('Publier', type: :checkbox)
      expect(page).to have_css('label.fr-toggle__label[data-fr-checked-label="Publié"][data-fr-unchecked-label="Brouillon"]')
      expect(page).to have_css('fieldset legend', text: ReleaseNote.human_attribute_name(:categories))
      ReleaseNote::CATEGORIES.each do |category|
        expect(page).to have_field(category.humanize, type: :checkbox)
      end
      expect(page).to have_button('Valider')
      expect(page).not_to have_link('Ajouter une note')
      expect(page).not_to have_button('Supprimer cette note')
    end
  end

  context 'with a persisted release note' do
    let(:release_note) { build_stubbed(:release_note) }

    it 'renders the new note link and the delete button' do
      subject

      expect(page).to have_link('Ajouter une note', href: "/super_admins/release_notes/new?date=#{release_note.released_on}")
      expect(page).to have_button('Supprimer cette note')
      expect(page).to have_css("button[data-turbo-confirm='Supprimer cette note\u00A0?']")
    end
  end

  context 'with category errors' do
    let(:release_note) { build(:release_note, categories: []) }

    before { release_note.validate }

    it 'links the error message to the categories fieldset' do
      subject

      error_id = "categories_errors_release_note"
      expect(page).to have_css("fieldset.fr-fieldset--error[role='group'][aria-labelledby~='#{error_id}']")
      expect(page).to have_css(".fr-messages-group[aria-live='assertive'] p.fr-message--error##{error_id}")
    end
  end
end
