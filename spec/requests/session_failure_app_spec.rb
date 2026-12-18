# frozen_string_literal: true

describe 'the session failure app', type: :request do
  # No seeded super admin: the OTP secret is the point of this one.
  let_it_be(:super_admin) { create(:super_admin, :with_otp) }

  let(:password) { users.default_password }
  let(:usager) { users.usager }

  context 'when the session has been revoked' do
    before do
      post_user_session(usager)
      usager.revoke_sessions!(reason: :logout_all)
    end

    it 'redirects an ordinary request, and says why' do
      get profil_path

      expect(response).to redirect_to(new_user_session_path)
      expect(flash[:alert]).to eq(I18n.t('devise.failure.logout_all'))
    end

    it 'redirects a turbo stream request, like any other' do
      get profil_path, headers: { 'Accept' => 'text/vnd.turbo-stream.html' }

      expect(response).to redirect_to(new_user_session_path)
    end

    # The frame follows the redirect with its header; the sign in page it gets
    # asks Turbo to load it again as a whole page, and keeps the flash for it.
    it 'leaves a turbo frame for the sign in page, and still says why' do
      get profil_path, headers: { 'Turbo-Frame' => 'a-modal' }
      expect(response).to redirect_to(new_user_session_path)

      follow_redirect!(headers: { 'Turbo-Frame' => 'a-modal' })
      expect(response.body).to include('<meta name="turbo-visit-control" content="reload">')

      get new_user_session_path

      expect(response.body).to include(I18n.t('devise.failure.logout_all'))
      expect(response.body).not_to include('turbo-visit-control')
    end

    # Only the first failing frame has a reason to compute, and each frame lands
    # on the sign in page before the whole page loads it: the reason has to
    # outlast every frame that fails in between.
    it 'keeps its reason through the frames that fail before the sign in page' do
      ['a-modal', 'a-sibling-modal', 'another-modal'].each do |frame|
        get profil_path, headers: { 'Turbo-Frame' => frame }
        follow_redirect!(headers: { 'Turbo-Frame' => frame })
      end

      get new_user_session_path

      expect(response.body).to include(I18n.t('devise.failure.logout_all'))
    end

    it 'still explains itself after the turbo path, and does not repeat itself' do
      get profil_path, headers: { 'Turbo-Frame' => 'a-modal' }
      expect(flash[:alert]).to eq(I18n.t('devise.failure.logout_all'))

      # A wrong password must not be answered with "you signed out everywhere".
      post user_session_path, params: { user: { email: usager.email, password: 'nope' } }
      expect(flash[:alert]).not_to eq(I18n.t('devise.failure.logout_all'))
    end

    # Devise answers an XHR client a 401 carrying the message. Turbo does not
    # set X-Requested-With, so the two never overlap -- but an XHR that also
    # advertises turbo-stream must keep the body it had.
    it 'leaves an XHR client the 401 body Devise gives it' do
      get profil_path, xhr: true, headers: { 'Accept' => 'text/vnd.turbo-stream.html' }

      expect(response).to have_http_status(:unauthorized)
      expect(response.body).to eq(I18n.t('devise.failure.logout_all'))
    end

    # The frame URL is a fragment; where they were is the page around it.
    it 'sends them back to the page around the frame after signing in' do
      get profil_path,
        headers: { 'Turbo-Frame' => 'a-modal', 'Referer' => "http://www.example.com#{dossiers_path}?page=2" }

      expect(session['user_return_to']).to eq("#{dossiers_path}?page=2")
    end

    it 'refuses a referer pointing somewhere else entirely' do
      get profil_path,
        headers: { 'Turbo-Frame' => 'a-modal', 'Referer' => 'https://evil.example.org/phishing' }

      expect(session['user_return_to']).to eq(profil_path)
    end

    # Storing nothing would send them to the root after signing in; Devise's own
    # rule -- the path they attempted -- is a better answer than none.
    it 'falls back to the attempted path when the referer is unusable' do
      get profil_path, headers: { 'Turbo-Frame' => 'a-modal' }

      expect(session['user_return_to']).to eq(profil_path)
    end

    # The reason exists only on the first rejected request: the scope is logged
    # out by then, so nothing recomputes it. The app's fetch helper reloads and
    # throws the 401 body away, so the flash has to carry it.
    it 'still explains itself when the 401 body is thrown away' do
      get profil_path, xhr: true
      expect(response).to have_http_status(:unauthorized)

      # What the fetch helper does with that 401: reload, and land on the sign
      # in page through one more failure that has no reason left to compute.
      get profil_path
      follow_redirect!

      expect(response.body).to include(I18n.t('devise.failure.logout_all'))
    end

    it 'reads the reason once, so the next failure does not inherit it' do
      get profil_path
      get profil_path

      expect(flash[:alert]).to eq(I18n.t('devise.failure.unauthenticated'))
    end
  end

  # Two scopes share one request. The usager's session is fetched by
  # `set_sentry_user` on every page, the manager's by its own filter.
  it 'does not show one scope reason on another scope sign in page' do
    post_user_session(usager)
    usager.revoke_sessions!(reason: :logout_all)

    get manager_root_path

    expect(response).to redirect_to(new_super_admin_session_path)
    expect(flash[:alert]).to eq(I18n.t('devise.failure.unauthenticated'))
  end

  # Agent pages redirect from their own filter, not from the failure app, and
  # must not send them back to the fragment either.
  it 'sends an instructeur back to the page around the frame after signing in' do
    post_user_session(instructeurs.default.user)
    instructeurs.default.user.revoke_sessions!(reason: :logout_all)

    get synthese_instructeur_procedures_path,
      headers: { 'Turbo-Frame' => 'synthese-content', 'Referer' => "http://www.example.com#{instructeur_procedures_path}" }

    expect(response).to redirect_to(new_user_session_path)
    expect(session['user_return_to']).to eq(instructeur_procedures_path)
  end

  it 'makes the super admin sign in page leave a turbo frame too' do
    get new_super_admin_session_path, headers: { 'Turbo-Frame' => 'a-modal' }

    expect(response.body).to include('<meta name="turbo-visit-control" content="reload">')
  end

  # The failure app sees every authentication failure, ordinary ones included.
  it 'leaves a wrong password on the sign in form, without a 401' do
    post user_session_path, params: { user: { email: usager.email, password: 'not-the-password' } }

    # 422 is what Devise answers a Turbo form submission it re-renders. What
    # matters is that the form comes back with its error, and not a bare 401.
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('user[password]')
  end

  context 'when the account has never been confirmed' do
    let_it_be(:unconfirmed) { create(:user, :unconfirmed, password: SECURE_PASSWORD) }
    let(:signed_email) { Rack::Utils.parse_nested_query(URI.parse(response.location).query)['email'] }
    let(:decrypted_email) { MessageEncryptorService.new.decrypt_and_verify(signed_email, purpose: :email_confirmation) }

    it 'sends the right password to the email confirmation page' do
      post_user_session(unconfirmed, password: SECURE_PASSWORD)

      expect(response).to redirect_to(%r{/users/confirmation/new\?email=})
      expect(decrypted_email).to eq(unconfirmed.email)
      expect(flash[:alert]).to be_nil
    end

    it 'keeps the redirection when the form posts with a query string' do
      post user_session_path(with_particulier: true), params: { user: { email: unconfirmed.email, password: SECURE_PASSWORD } }

      expect(response).to redirect_to(%r{/users/confirmation/new\?email=})
    end

    it 'hands over the address as stored, whatever its case and spaces' do
      post user_session_path, params: { user: { email: "  #{unconfirmed.email.upcase} ", password: SECURE_PASSWORD } }

      expect(decrypted_email).to eq(unconfirmed.email)
      expect(session['user_return_to_email']).to eq(unconfirmed.email)
    end

    it 'leaves a wrong password on the sign in form' do
      post_user_session(unconfirmed, password: 'not-the-password')

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'keeps the current answer outside the sign in form' do
      login_as(unconfirmed, scope: :user)

      get profil_path

      expect(response).to redirect_to(new_user_session_path)
      expect(flash[:alert]).to eq(I18n.t('devise.failure.unconfirmed'))
    end

    it 'keeps the current answer when the sign in page is only read' do
      login_as(unconfirmed, scope: :user)

      get new_user_session_path

      expect(response).to redirect_to(new_user_session_path)
      expect(flash[:alert]).to eq(I18n.t('devise.failure.unconfirmed'))
    end

    it 'keeps the current answer for a post that is not the sign in form' do
      login_as(unconfirmed, scope: :user)

      post transfer_all_dossiers_path

      expect(response).to redirect_to(new_user_session_path)
      expect(flash[:alert]).to eq(I18n.t('devise.failure.unconfirmed'))
    end

    it 'keeps the 401 Devise gives an XHR client' do
      post user_session_path, params: { user: { email: unconfirmed.email, password: SECURE_PASSWORD } }, xhr: true

      expect(response).to have_http_status(:unauthorized)
    end

    it 'keeps the sign in page a turbo frame knows how to leave' do
      post user_session_path,
        params: { user: { email: unconfirmed.email, password: SECURE_PASSWORD } },
        headers: { 'Turbo-Frame' => 'a-modal' }

      expect(response).to redirect_to(new_user_session_path)
      expect(flash[:alert]).to eq(I18n.t('devise.failure.unconfirmed'))
    end
  end
end
