# frozen_string_literal: true

describe AllowedAPIDomainValidator do
  describe '.allowed?' do
    before do
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with('ALLOWED_API_DOMAINS_FROM_FRONTEND', '').and_return("https://rnb-api.beta.gouv.fr, https://editeur.example.com")
    end

    it 'allows .gouv.fr names' do
      expect(described_class.allowed?("https://data.gouv.fr/api")).to be(true)
      expect(described_class.allowed?("https://API.Interieur.GOUV.FR./hook")).to be(true)
    end

    it 'allows the listed names and their subdomains' do
      expect(described_class.allowed?("https://rnb-api.beta.gouv.fr/api")).to be(true)
      expect(described_class.allowed?("https://editeur.example.com/hook")).to be(true)
      expect(described_class.allowed?("https://webhooks.editeur.example.com/hook")).to be(true)
    end

    it 'refuses any other name' do
      expect(described_class.allowed?("https://startup.beta.gouv.fr/api")).to be(false)
      expect(described_class.allowed?("https://faux-editeur.example.com/hook")).to be(false)
      expect(described_class.allowed?("https://editeur.example.com.evil.fr/hook")).to be(false)
      expect(described_class.allowed?("https://gouv.fr.evil.fr/hook")).to be(false)
      expect(described_class.allowed?("https://93.184.216.34/hook")).to be(false)
      expect(described_class.allowed?("not a url")).to be(false)
      expect(described_class.allowed?(nil)).to be(false)
    end
  end
end
