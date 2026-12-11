# frozen_string_literal: true

describe ContactForm do
  describe 'question_type validation' do
    let(:user) { create(:user) }

    it 'accepts valid public question_type' do
      form = ContactForm.new(question_type: ContactForm::TYPE_INFO, subject: 'Test', text: 'Test', user:)
      form.valid?
      expect(form.errors[:question_type]).to be_empty
    end

    it 'accepts valid admin question_type' do
      form = ContactForm.new(question_type: ContactForm::ADMIN_TYPE_RDV, subject: 'Test', text: 'Test', user:, for_admin: true)
      form.valid?
      expect(form.errors[:question_type]).to be_empty
    end

    it 'rejects arbitrary question_type' do
      form = ContactForm.new(question_type: 'malicious_type', subject: 'Test', text: 'Test', user:)
      expect(form).not_to be_valid
      expect(form.errors[:question_type]).to be_present
    end
  end

  describe 'question about the review of an application' do
    it 'is never sent to the support' do
      form = ContactForm.new(question_type: ContactForm::TYPE_INSTRUCTION, subject: 'Test', text: 'Test', user: users.usager)
      form.valid?
      expect(form.errors).to be_of_kind(:question_type, :exclusion)
    end
  end

  describe '#selectable_applications' do
    it 'lists the dossiers of the user' do
      expect(ContactForm.new.selectable_applications).to eq([])
      expect(ContactForm.new(user: users.usager).selectable_applications).to include(dossiers.en_construction, dossiers.brouillon)
    end

    it 'includes the prefilled dossier beyond the limit' do
      stub_const('ContactForm::SELECTABLE_APPLICATIONS_LIMIT', 1)
      dossier = users.usager.dossiers.visible_by_user.order(:updated_at).first

      expect(ContactForm.new(user: users.usager, dossier_id: dossier.id).selectable_applications).to include(dossier)
    end
  end

  describe 'normalization' do
    it 'strips subject and text' do
      form = ContactForm.new(subject: '  Hello  ', text: "  world\n")
      expect(form.subject).to eq('Hello')
      expect(form.text).to eq('world')
    end

    it 'sanitizes email' do
      form = ContactForm.new(email: '  Foo@Example.COM ')
      expect(form.email).to eq('foo@example.com')
    end
  end
end
