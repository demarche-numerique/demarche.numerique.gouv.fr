# frozen_string_literal: true

describe ContactMeansConcern do
  let(:link) { 'https://exemple.gouv.fr/contact' }
  let(:email) { 'contact@exemple.gouv.fr' }

  context 'without checkboxes, as in a CSV import' do
    it 'counts a filled in field as a chosen mean' do
      contact = ContactInformation.new(contact_link: link)
      expect(contact.contact_by_link).to be(true)
      expect(contact.contact_by_email).to be(false)
    end
  end

  context 'when a mean is unchecked but its field is still filled in' do
    subject(:contact) { ContactInformation.new(contact_by_link: '1', contact_by_email: '0', contact_link: link, email:) }

    before { contact.validate }

    it 'drops its value' do
      expect(contact.email).to be_nil
      expect(contact.contact_link).to eq(link)
    end
  end

  it 'applies to the service of a procedure too' do
    service = Service.new(contact_by_link: '0', contact_by_email: '1', contact_link: link, email:)
    service.validate
    expect(service.contact_link).to be_nil
    expect(service.email).to eq(email)
  end
end
