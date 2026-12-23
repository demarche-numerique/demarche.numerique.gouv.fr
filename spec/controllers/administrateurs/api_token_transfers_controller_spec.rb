# frozen_string_literal: true

describe Administrateurs::APITokenTransfersController, type: :controller do
  let(:owner) { administrateurs.default }
  let(:recipient) { administrateurs.blank }
  let(:shared) { procedures.individual }
  let(:api_token) { APIToken.generate(owner, allowed_procedure_ids: [shared.id]).first }

  before { shared.administrateurs << recipient }

  context 'as the owner' do
    before { sign_in(owner.user) }

    describe 'new' do
      render_views

      let(:partial) { create(:administrateur) }
      let(:support) { create(:administrateur) }
      let(:ineligible_administrators) { response.parsed_body.at_css('#ineligible-administrators') }

      before do
        api_token.update!(allowed_procedure_ids: [shared.id, procedures.brouillon.id])
        procedures.brouillon.administrateurs << recipient
        shared.administrateurs << partial
        [shared, procedures.brouillon].each { AdministrateursProcedure.create!(procedure: it, administrateur: support, manager: true) }
        recipient.user.update!(last_sign_in_at: Time.zone.local(2025, 3, 3), current_sign_in_at: Time.zone.local(2026, 12, 1))
      end

      it 'proposes the token to the co-administrateurs covering it outside support, and lists what the others miss' do
        get :new, params: { api_token_id: api_token.id }

        expect(response.parsed_body.css('input[name="recipient_id"]').map { it['value'] }).to eq([recipient.id.to_s])
        expect(response.parsed_body.at_css('input[name="recipient_id"] + label .fr-hint-text').text.squish).to eq('dernière connexion le 1er décembre 2026')

        missing = ineligible_administrators.at_css('details')
        expect(missing.at_css('summary').text.squish).to eq("#{partial.email} : il manque 1 démarche")
        expect(missing.css('li a').map { [it.text, it['href']] }).to eq([[procedures.brouillon.libelle, admin_procedure_administrateurs_path(procedures.brouillon)]])
      end
    end

    describe 'create' do
      render_views

      it 'proposes the token and tells the recipient' do
        expect { post :create, params: { api_token_id: api_token.id, recipient_id: recipient.id } }
          .to have_enqueued_mail(APITokenMailer, :transfer_proposed)
        expect(api_token.reload.transfer_recipient).to eq(recipient)
        expect(response).to redirect_to(edit_admin_api_token_path(api_token))
      end

      it 'refuses an administrateur who does not cover the token, and says so under the choice' do
        post :create, params: { api_token_id: api_token.id, recipient_id: create(:administrateur).id }
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.at_css('fieldset .fr-message--error').text).to eq('Choisissez un administrateur qui administre toutes les démarches du jeton.')
        expect(api_token.reload.transfer_recipient).to be_nil
      end
    end

    context 'when the token can no longer be handed over' do
      before { api_token.update_column(:expires_at, 1.day.ago.to_date) }

      it 'sends back to the token, from the choice as from its sending' do
        get :new, params: { api_token_id: api_token.id }
        expect(response).to redirect_to(edit_admin_api_token_path(api_token))
        expect(flash.alert).to eq('Ce jeton ne peut pas être transmis.')

        post :create, params: { api_token_id: api_token.id, recipient_id: recipient.id }
        expect(response).to redirect_to(edit_admin_api_token_path(api_token))
      end
    end
  end

  context 'as a co-administrateur who does not own the token' do
    before { sign_in(recipient.user) }

    it 'cannot propose it' do
      expect { post :create, params: { api_token_id: api_token.id, recipient_id: recipient.id } }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  context 'as the recipient' do
    before do
      api_token.propose_transfer!(recipient, by: owner)
      sign_in(recipient.user)
    end

    describe 'accept' do
      it 'takes the token over and tells the former owner' do
        expect { post :accept, params: { api_token_id: api_token.id } }
          .to have_enqueued_mail(APITokenMailer, :transfer_accepted)
        expect(api_token.reload.administrateur).to eq(recipient)
      end

      it 'shows the name its former owner gave it as text' do
        api_token.update!(name: '<a href="https://example.com">Prod</a>')
        post :accept, params: { api_token_id: api_token.id }
        expect(flash.notice).to include('&lt;a href=')
      end
    end

    context 'when the proposal can no longer be accepted' do
      before { api_token.update_column(:expires_at, 1.day.ago.to_date) }

      it 'shows nothing of it, and does not hand it over' do
        get :show, params: { api_token_id: api_token.id }
        expect(response).to redirect_to(profil_path)

        post :accept, params: { api_token_id: api_token.id }
        expect(api_token.reload.administrateur).to eq(owner)
      end
    end

    describe 'decline' do
      it 'withdraws the proposal and tells the owner' do
        expect { post :decline, params: { api_token_id: api_token.id } }
          .to have_enqueued_mail(APITokenMailer, :transfer_declined)
        expect(api_token.reload.transfer_recipient).to be_nil
      end
    end
  end

  context 'as an administrateur the token is not proposed to' do
    before do
      api_token.propose_transfer!(recipient, by: owner)
      sign_in(create(:administrateur).user)
    end

    it 'sees nothing of it' do
      get :show, params: { api_token_id: api_token.id }
      expect(response).to redirect_to(profil_path)
      expect(flash.alert).to eq('Cette proposition n’est plus en cours.')
    end
  end
end
