# frozen_string_literal: true

describe 'wcag rules for usager', js: true do
  let(:procedure) { create(:procedure, :published, :with_service, :for_individual) }
  let(:password) { SECURE_PASSWORD }
  let(:litteraire_user) { create(:user, password: password) }

  def test_aria_label_do_not_mix_with_title_attribute
    # minimum: 0 — a page with no such element is the expected outcome; without
    # it Capybara retries for default_max_wait_time before returning empty.
    elements = page.all("[aria-label][title]", minimum: 0)
    elements.each do |element|
      expect(element[:title]).to be_blank, "path=#{path}, element title=\"#{element[:title]}\" mixes aria-label and title attributes"
    end
  end

  def test_expect_axe_clean_without_main_navigation
    # On page without main navigation content (like anonymous home page),
    # there are either a bug in axe, either dsfr markup is not conform to wcag2a.
    # There is no issue on pages having a child navigation.
    expect(page).to be_axe_clean.excluding("#modal-header__menu")
    expect(page).to be_axe_clean.within("#modal-header__menu").skipping("aria-prohibited-attr")
  end

  context 'pages without the need to be logged in' do
    before do
      visit path
    end

    context 'homepage' do
      let(:path) { root_path }
      it 'pass wcag tests' do
        test_aria_label_do_not_mix_with_title_attribute
        test_expect_axe_clean_without_main_navigation
      end
    end

    context 'sign_up page' do
      let(:path) { new_user_registration_path }
      it 'pass wcag tests' do
        test_aria_label_do_not_mix_with_title_attribute
        test_expect_axe_clean_without_main_navigation
      end
    end

    scenario 'account confirmation page' do
      visit new_user_registration_path

      fill_in :user_email, with: "some@email.com"
      fill_in :user_password, with: "epeciusetuir"

      perform_enqueued_jobs do
        click_button 'Créer un compte'
        test_expect_axe_clean_without_main_navigation
      end
    end

    context 'sign_up confirmation' do
      let(:path) { user_confirmation_path("user[email]" => "some@email.com") }

      it 'pass wcag tests' do
        test_aria_label_do_not_mix_with_title_attribute
      end
    end

    context 'sign_in page' do
      let(:path) { new_user_session_path }
      it 'pass wcag tests' do
        test_aria_label_do_not_mix_with_title_attribute
        test_expect_axe_clean_without_main_navigation
      end
    end

    context 'password edit page' do
      let(:user) { create(:user, email: 'reset@pass.world', password: SECURE_PASSWORD, password_confirmation: SECURE_PASSWORD, reset_password_token: SecureRandom.hex) }
      let(:path) { edit_user_password_path(reset_password_token: user.reset_password_token) }
      it 'pass wcag tests' do
        test_aria_label_do_not_mix_with_title_attribute
        test_expect_axe_clean_without_main_navigation
      end
    end

    context 'password edit for experts' do
      let(:procedure) { create(:procedure, :published) }
      let(:avis) { create(:avis, dossier: create(:dossier, procedure: procedure)) }
      let(:path) { sign_up_expert_avis_path(procedure_id: procedure.id, id: avis.id, email: avis.expert.email) }
      it 'pass wcag tests' do
        test_aria_label_do_not_mix_with_title_attribute
        test_expect_axe_clean_without_main_navigation
      end
    end

    context 'contact page' do
      let(:path) { contact_path }
      it 'pass wcag tests' do
        test_aria_label_do_not_mix_with_title_attribute
        test_expect_axe_clean_without_main_navigation
      end
    end

    context 'commencer page' do
      let(:path) { commencer_path(path: procedure.path) }
      it 'pass wcag tests' do
        test_aria_label_do_not_mix_with_title_attribute
        test_expect_axe_clean_without_main_navigation
      end
    end

    scenario 'commencer page, help dropdown' do
      visit commencer_path(path: procedure.reload.path)

      page.find(".fr-header__body .help-btn").click
      test_expect_axe_clean_without_main_navigation
    end
  end

  context "logged in, depot d’un dossier as individual" do
    before do
      login_as litteraire_user, scope: :user
      visit commencer_path(path: procedure.reload.path)
    end

    scenario 'écran identité usager' do
      click_on 'Commencer un dossier'
      expect(page).to be_axe_clean
    end

    # with no surprise, there's a lot of work on this one
    scenario "dépot d’un dossier" do
      click_on 'Commencer un dossier'

      find('label', text: "Pour vous").click
      within('.individual-infos') do
        fill_in('Prénom', with: 'prenom')
        fill_in('Nom', with: 'nom')
      end
      within "#identite-form" do
        click_on 'Continuer'
      end

      expect(page).to be_axe_clean
    end
  end

  context "logged in, depot d’un dossier entreprise" do
    let(:procedure) { create(:procedure, :with_service, :published) }

    before do
      login_as litteraire_user, scope: :user
      visit commencer_path(path: procedure.reload.path)
    end

    scenario "écran identification de l’entreprise" do
      click_on 'Commencer un dossier'
      expect(page).to be_axe_clean
    end
  end

  context "logged in, avec des dossiers déposés" do
    let(:dossier) { create(:dossier, :with_individual, procedure: procedure, user: litteraire_user) }
    before do
      login_as litteraire_user, scope: :user
    end

    scenario 'liste des dossiers sans dossiers' do
      visit dossiers_path
      expect(page).to be_axe_clean
    end

    scenario 'liste des dossiers avec des dossiers' do
      dossier
      visit dossiers_path
      expect(page).to be_axe_clean
      within("#dossier_#{dossier.id}") { click_on 'Actions' }
      expect(page).to have_css('#dossier-actions-modal-title')
      expect(page).to be_axe_clean
    end

    scenario 'dossier' do
      visit dossier_path(dossier)
      expect(page).to be_axe_clean
    end

    scenario 'merci' do
      visit merci_dossier_path(dossier)
      expect(page).to be_axe_clean
    end

    scenario 'demande' do
      visit demande_dossier_path(dossier)
      expect(page).to be_axe_clean
    end

    scenario 'modifier' do
      visit modifier_dossier_path(dossier)
      expect(page).to be_axe_clean
    end

    scenario 'brouillon' do
      visit brouillon_dossier_path(dossier)
      expect(page).to be_axe_clean
    end

    scenario 'modale des invités' do
      # DSFR names a dialog lacking aria-labelledby after its opening button.
      labelled_dialog = 'dialog#dossier-invites-modal-dialog[aria-labelledby="dossier-invites-modal-dialog-title"]'

      visit brouillon_dossier_path(dossier)
      expect(page).to have_css(labelled_dialog, visible: :all)

      click_on "Inviter une personne à modifier ce dossier"
      expect(page).to have_button("Envoyer une invitation", visible: true)
      expect(page).to have_css(labelled_dialog)
      expect(page).to have_css('#dossier-invites-modal-dialog-title', text: 'Gestion des invités', count: 1)
      expect(page).to be_axe_clean.within('#dossier-invites-modal-dialog')
    end

    scenario 'modale de la messagerie désactivée' do
      dossier.update_columns(state: Dossier.states.fetch(:en_construction), archived: true)
      visit messagerie_dossier_path(dossier)
      click_on "+ d’infos"
      expect(page).to have_selector('#messagerie-close-explanations', visible: true)
      expect(page).to be_axe_clean.within('#messagerie-close-explanations')
    end
  end

  context "logged in, messagerie avec des messages" do
    before do
      login_as users.usager, scope: :user
    end

    scenario 'messagerie avec des messages' do
      visit messagerie_dossier_path(dossiers.en_construction)
      expect(page).to be_axe_clean
    end
  end
end
