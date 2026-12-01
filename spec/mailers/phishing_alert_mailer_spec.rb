# frozen_string_literal: true

RSpec.describe PhishingAlertMailer, type: :mailer do
  describe '.notify' do
    let(:user) { users.usager }
    let(:mail) { described_class.notify(user).deliver_now }

    it 'warns the account owner, in French, that their password was reset' do
      user.update!(locale: 'fr')

      french = I18n.with_locale(:en) { mail }
      body = french.html_part.body.to_s

      expect(french.to).to eq([user.email])
      expect(body).to include("Nous pensons que votre compte <b>#{user.email}</b> a été la cible d’une tentative")
      expect(body).to include('<b>nous avons réinitialisé votre mot de passe</b>')
    end

    it "is written in the account owner's locale, not the sender's" do
      user.update!(locale: 'en')

      english = I18n.with_locale(:fr) { mail }
      body = english.html_part.body.to_s

      expect(english.subject).to eq('Possible fraudulent use of your account detected')
      expect(body).to include("We believe your account <b>#{user.email}</b> has been targeted by a")
      expect(body).to include('<b>we have reset your password</b>')
      expect(body).not_to include('Nous pensons')
    end
  end
end
