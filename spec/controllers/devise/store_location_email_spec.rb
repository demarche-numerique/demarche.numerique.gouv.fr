# frozen_string_literal: true

RSpec.describe "Devise stored location tied to an email", type: :controller do
  controller(ApplicationController) {}

  let(:location) { "/commencer/ma-demarche?prefill_token=T&test=true" }

  before { subject.store_location_for(:user, location) }

  context "without an email" do
    it "gives the location to any account" do
      expect(subject.stored_location_for(users.usager)).to eq(location)
    end
  end

  context "with an email" do
    before { subject.tie_stored_location_to_email(:user, users.usager.email) }

    it "gives the whole location to the account with this email" do
      expect(subject.stored_location_for(users.usager)).to eq(location)
    end

    it "reads the account signed in when only given the scope" do
      sign_in users.usager

      expect(subject.stored_location_for(:user)).to eq(location)
    end

    it "leaves the prefill_token out for another account" do
      expect(subject.stored_location_for(administrateurs.default.user)).to eq("/commencer/ma-demarche?test=true")
    end

    it "leaves the prefill_token out when nobody is signed in" do
      expect(subject.stored_location_for(:user)).to eq("/commencer/ma-demarche?test=true")
    end

    it "forgets the email once the location is used" do
      subject.stored_location_for(users.usager)

      expect(subject.stored_location_email_for(:user)).to be_nil
    end

    it "forgets the email once the location is cleared" do
      subject.clear_stored_location_for(:user)

      expect(subject.stored_location_email_for(:user)).to be_nil
    end

    it "forgets the email with the next location" do
      subject.store_location_for(:user, "/dossiers")

      expect(subject.stored_location_email_for(:user)).to be_nil
    end

    it "stays tied when the next location is too large to be stored" do
      subject.store_location_for(:user, "/commencer/x?champ=#{'a' * 1024}")

      expect(subject.get_stored_location_for(:user)).to eq(location)
      expect(subject.stored_location_email_for(:user)).to eq(users.usager.email)
    end
  end
end
