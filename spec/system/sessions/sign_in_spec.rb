# frozen_string_literal: true

describe 'Signin in:' do
  let!(:user) { create(:user, password: password) }
  let(:password) { SECURE_PASSWORD }

  scenario 'an existing user can sign-in' do
    visit root_path
    click_on 'Se connecter', match: :first

    try_sign_in_with user.email, 'invalid-password'
    expect(page).to have_content 'Adresse électronique ou mot de passe incorrect.'
    expect(page).to have_field('Adresse électronique', with: user.email)

    sign_in_with user.email, password
    expect(page).to have_current_path dossiers_path
    expect(page).to have_content('Connecté(e).')
    expect(page).not_to have_content('Vous pouvez à tout moment alterner')
  end

  context 'user has multiple profiles' do
    let!(:instructeur) { create(:instructeur,    user: user) }
    let!(:admin)       { create(:administrateur, user: user, instructeur: instructeur) }

    scenario 'he can sign-in and he is notified in flash' do
      visit root_path
      click_on 'Se connecter', match: :first

      sign_in_with user.email, password
      expect(page).to have_current_path admin_procedures_path
      expect(page).to have_content('Vous êtes connecté(e) ! Vous pouvez à tout moment alterner entre vos différents profils : administrateur, instructeur et usager.')
    end
  end

  context 'when the user is an administrateur who must use ProConnect' do
    let(:admin) { administrateurs.default }

    before do
      allow(ProConnectService).to receive(:enabled?).and_return(true)
      allow(FranceConnectService).to receive(:enabled?).and_return(true)
      Flipper.enable(:pro_connect_required_for_all_administrateurs)
    end

    scenario 'the password is refused and ProConnect is offered instead, without marking the browser' do
      visit root_path
      click_on 'Se connecter', match: :first

      try_sign_in_with admin.email, users.default_password

      expect(page).to have_current_path(pro_connect_path(force_pro_connect: true))
      expect(page).to have_content('Vous devez utiliser ProConnect pour vous connecter à votre espace administrateur.')
      expect(page).to have_link('S’identifier avec ProConnect')
      expect(page).not_to have_field(:user_password)
      expect(page).not_to have_content('Vous représentez une entreprise ou une association ?')
      within('.fr-header__tools') do
        expect(page).not_to have_link('Se connecter')
        expect(page).not_to have_link('Professionnel')
      end

      visit new_user_session_path
      expect(page).to have_field(:user_password)
    end

    context 'when the migration to ProConnect is open' do
      before { Flipper.enable(:administrateur_pro_connect_migration) }

      scenario 'the password opens the migration page' do
        visit new_user_session_path
        try_sign_in_with admin.email, users.default_password

        expect(page).to have_current_path(pro_connect_migration_path)
        expect(page).to have_link('Migrer vers ProConnect', href: pro_connect_login_path(migration: true))
      end

      scenario 'a nominative address of the same domain takes the account over with the code sent to the old one, and a "no" closes the old address' do
        old_email = admin.email
        migrate(old_email, pro_connect_email: 'camille.dupont@exemple.fr')

        expect(page).to have_text('Compte partagé ?')
        choose 'Non'
        click_on 'Terminer ma migration vers ProConnect'

        expect(page).to have_text('Migration terminée')
        expect(page).to have_text("L’accès à ce compte avec l’adresse #{old_email} sera désactivé")
        expect(admin.user.reload.email).to eq('camille.dupont@exemple.fr')

        Capybara.reset_sessions!
        visit new_user_session_path
        try_sign_in_with old_email, users.default_password
        expect(page).to have_text('Adresse électronique ou mot de passe incorrect.')
      end

      scenario 'after a "yes", a co-holder migrates in turn with the old address and gets its procedures' do
        old_email = admin.email
        migrate(old_email, pro_connect_email: 'camille.dupont@exemple.fr')
        choose 'Oui'
        click_on 'Terminer ma migration vers ProConnect'
        expect(page).to have_text('Vous êtes maintenant la seule personne')

        Capybara.reset_sessions!
        ActionMailer::Base.deliveries.clear
        migrate(old_email, pro_connect_email: 'dominique.martin@exemple.fr')

        expect(page).to have_text('Migration terminée')
        expect(page).to have_text('Les autres personnes qui administrent')
        expect(User.find_by!(email: 'dominique.martin@exemple.fr').administrateur.procedures).to match_array(admin.reload.procedures)
      end

      scenario 'a nominative address that already has an account receives the procedures and the api tokens of the shared account' do
        old_email = admin.email
        token = APIToken.generate(admin).first
        migrate(old_email, pro_connect_email: users.usager.email)

        choose 'Oui'
        expect(page).to have_text('seront accessibles depuis votre compte existant')
        expect(page).to have_text("continueront d’arriver à l’adresse #{old_email}")
        click_on 'Terminer ma migration vers ProConnect'

        expect(page).to have_text('sont maintenant accessibles depuis votre compte')
        expect(users.usager.reload.administrateur.procedures).to match_array(admin.reload.procedures)
        expect(token.reload.administrateur).to eq(users.usager.administrateur)
        expect(admin.user.reload.email).to eq(old_email)

        Capybara.reset_sessions!
        migrate(old_email, pro_connect_email: 'dominique.martin@exemple.fr')

        expect(page).to have_text('Migration terminée')
        expect(page).to have_text("Les jetons d’API de ce compte sont au nom de #{users.usager.email}")
        expect(User.find_by!(email: 'dominique.martin@exemple.fr').administrateur.procedures).to match_array(admin.procedures)
      end

      def migrate(old_email, pro_connect_email:)
        stub_pro_connect(email: pro_connect_email)

        visit new_user_session_path
        try_sign_in_with old_email, users.default_password
        click_on 'Migrer vers ProConnect'
        perform_enqueued_jobs

        expect(page).to have_text('Vérification de votre identité')
        fill_in 'Code de sécurité', with: open_email(old_email).body.to_s[/>\s*(\d{6})\s*</, 1]
        click_on 'Valider le code de sécurité'
      end
    end

    scenario 'a ProConnect sign in makes the browser offer only ProConnect, unless a citizen asks for the full form' do
      mark_browser_with_a_pro_connect_sign_in

      visit root_path
      within('.fr-header__tools') { expect(page).to have_link('Se connecter', href: pro_connect_path) }

      visit pro_connect_path
      expect(page).not_to have_field(:user_password)
      expect(page).not_to have_content('Vous représentez une entreprise ou une association ?')
      within('.fr-header__tools') do
        expect(page).not_to have_link('Se connecter')
        expect(page).not_to have_link('Professionnel')
      end

      visit new_user_session_path
      expect(page).to have_link('S’identifier avec ProConnect')
      expect(page).not_to have_field(:user_password)
      expect(page).not_to have_link('S’identifier avec FranceConnect')

      click_on 'Se connecter sur votre espace'
      try_sign_in_with user.email, 'wrong-password'

      expect(page).to have_content('Adresse électronique ou mot de passe incorrect.')
      expect(page).to have_field(:user_password)
    end

    scenario 'the announcement shows on the sign-in pages, on a marked browser too' do
      expect_announcement_on_sign_in_pages

      mark_browser_with_a_pro_connect_sign_in

      expect_announcement_on_sign_in_pages
    end

    def mark_browser_with_a_pro_connect_sign_in
      stub_pro_connect(email: admin.email)
      visit pro_connect_path
      click_on 'S’identifier avec ProConnect'
      expect(page).to have_text('Voir mon profil')
      click_on 'Se déconnecter'
    end

    def expect_announcement_on_sign_in_pages
      [root_path, new_user_session_path, pro_connect_path].each do |path|
        visit path
        expect(page).to have_css('.fr-notice__title', text: 'Évolution du mode de connexion ADMINISTRATEUR')
      end
    end
  end

  scenario 'a company reaching ProConnect from the header is pointed to the sign-up page' do
    visit root_path
    within('.fr-header__tools') { click_on 'Professionnel' }
    expect(page).to have_current_path(pro_connect_path)
    expect(page).to have_content('La création d’un compte ProConnect peut actuellement prendre plusieurs jours.')

    click_on 'créez un compte'
    expect(page).to have_current_path(new_user_registration_path)
    expect(page).to have_field(:user_password)
  end

  scenario 'an existing user can lock its account' do
    visit root_path
    click_on 'Se connecter', match: :first

    5.times { try_sign_in_with user.email, 'bad password' }
    expect(user.reload.access_locked?).to be false

    try_sign_in_with user.email, 'bad password'
    expect(user.reload.access_locked?).to be true
  end

  context 'when visiting a procedure', js: true do
    let(:procedure) { procedures.individual }

    before do
      visit commencer_path(path: procedure.path)
    end

    scenario 'an existing user can sign-in and fill the procedure' do
      click_on I18n.t('views.shared.account.already_user')
      expect(page).to have_current_path new_user_session_path

      sign_in_with user.email, password

      expect(page).to have_current_path(commencer_path(path: procedure.path))
      click_on 'Commencer un dossier'

      expect(page).to have_current_path identite_dossier_path(user.reload.dossiers.last)
      expect(page).to have_content(procedure.libelle)
      find('label', text: 'Pour vous').click
      expect(page).to have_content "Votre identité"
    end
  end

  context 'when a user is not confirmed yet' do
    let!(:user) { create(:user, password: password, confirmed_at: nil) }

    scenario 'they land on the email confirmation page, ready to ask for a new email' do
      visit root_path
      click_on 'Se connecter', match: :first

      try_sign_in_with user.email, password

      expect(page).to have_current_path(%r{/users/confirmation/new\?email=})
      expect(page).to have_content("votre adresse électronique #{user.email}")
      expect(page).to have_button('Renvoyer un email de confirmation', disabled: false)
      expect(page).to have_css('[data-countdown-button-seconds-value="0"]')
      expect(page).not_to have_content('Vous devez confirmer votre compte par email.')
    end
  end

  def try_sign_in_with(email, password)
    fill_in :user_email, with: email
    fill_in :user_password, with: password

    click_on 'Se connecter'
  end
end
