# frozen_string_literal: true

require 'system/users/dossier_shared_examples.rb'

describe 'Invitations' do
  let(:owner) { create(:user) }
  let(:invited_user) { create(:user, email: 'user_invite@exemple.fr') }
  let(:procedure) { create(:simple_procedure) }
  let(:invite) { create(:invite, user: invited_user, dossier: dossier) }

  context 'when the dossier is a brouillon' do
    let!(:dossier) { create(:dossier, :with_individual, state: Dossier.states.fetch(:brouillon), user: owner, procedure: procedure) }

    scenario 'on the form, the owner of a dossier can invite another user to collaborate on the dossier', js: true do
      log_in(owner)
      navigate_to_brouillon(dossier)
      fill_in 'Texte obligatoire', with: 'Some edited value'
      send_invite_to "user_invite@exemple.fr"
      expect(page).to have_current_path(brouillon_dossier_path(dossier))
      expect(page).to have_text("Une invitation a été envoyée à user_invite@exemple.fr.")
      expect(page).to have_text("user_invite@exemple.fr")

      # Ensure unsaved edits to the form are not lost
      expect(page).to have_field('Texte obligatoire', with: 'Some edited value')
    end

    context 'when inviting someone without an existing account' do
      let(:invite) { create(:invite, dossier: dossier, user: nil) }

      before do
        allow(FranceConnectService).to receive(:enabled?).and_return(true)
        allow(ProConnectService).to receive(:enabled?).and_return(true)
      end

      scenario 'an invited user receiving the targeted_user_link sees all sign-in options', js: true do
        log_in(owner)
        navigate_to_brouillon(dossier)

        fill_in 'Texte obligatoire', with: 'Some edited value'

        send_invite_to "user_invite@exemple.fr"

        expect {
          perform_enqueued_jobs
        }.to change { TargetedUserLink.count }.from(0).to(1)

        invitation_email = open_email("user_invite@exemple.fr")
        targeted_user_link = TargetedUserLink.last
        expect(invitation_email).to have_link(targeted_user_link_url(targeted_user_link))

        page.reset_session!
        visit URI.parse(targeted_user_link_url(targeted_user_link)).request_uri
        expect(page).to have_current_path("/users/sign_in?context=invite")
        expect(page).to have_content('FranceConnect')
        expect(page).to have_content('ProConnect')
        expect(page).to have_link(I18n.t('views.shared.account.create', application_name: Current.application_name))
      end
    end

    context 'when inviting someone with an existing account' do
      let(:user) { create(:user) }

      scenario 'an invited user can sign in using the targeted_user_link link sent in the invitation email', js: true do
        log_in(owner)
        navigate_to_brouillon(dossier)

        fill_in 'Texte obligatoire', with: 'Some edited value'
        send_invite_to user.email

        expect {
          perform_enqueued_jobs
        }.to change { TargetedUserLink.count }.from(0).to(1)

        invitation_email = open_email(user.email)
        targeted_user_link = TargetedUserLink.last
        expect(targeted_user_link.user.email).to eq(user.email)
        expect(invitation_email).to have_link(targeted_user_link_url(targeted_user_link))

        page.reset_session!
        visit URI.parse(targeted_user_link_url(targeted_user_link)).request_uri
        expect(page).to have_current_path("/users/sign_in?context=invite")
      end
    end

    context 'when visiting targeted_user_link having an invite without user, but signed with another account' do
      let(:invite) { create(:invite, user: nil, email: 'target@email.com') }
      let!(:targeted_user_link) { create(:targeted_user_link, target_context: 'invite', target_model: invite) }
      let!(:another_user) { create(:user) }

      scenario 'the connected user is alterted he is not using the expected account' do
        log_in(another_user)
        visit targeted_user_link_path(targeted_user_link)
        expect(page).to have_current_path(targeted_user_link_path(targeted_user_link))
        expect(page).to have_content("L’invitation est à destination de #{targeted_user_link.target_email}")
      end
    end

    context 'when visiting targeted_user_link having an invite with user, but signed with another account' do
      let(:invite) { create(:invite, user: create(:user)) }
      let!(:targeted_user_link) { create(:targeted_user_link, target_context: 'invite', target_model: invite, user: invite.user) }
      let!(:another_user) { create(:user) }

      scenario 'the connected user is alterted he is not using the expected account' do
        log_in(another_user)
        visit targeted_user_link_path(targeted_user_link)
        expect(page).to have_current_path(targeted_user_link_path(targeted_user_link))
        expect(page).to have_content("L’invitation est à destination de #{targeted_user_link.target_email}")
      end
    end

    scenario 'an invited user can edit and check for errors', js: true do
      navigate_to_invited_dossier(invite)
      expect(page).to have_current_path(brouillon_dossier_path(dossier))

      expect(page).not_to have_button('Déposer le dossier')
      expect(page).to have_selector('.invite-cannot-submit')

      fill_in 'Texte obligatoire', with: ''
      click_on 'Vérifier le dossier'

      expect(page).to have_text('Votre dossier contient 1 champ en erreur')
      expect(page).to have_text('Texte obligatoire doit être rempli')

      fill_in 'Texte obligatoire', with: 'Du texte'
      blur
      expect(page).to have_field('Texte obligatoire', with: 'Du texte')
      click_on 'Vérifier le dossier'

      expect(page).to have_text('Le dossier est complet et correctement rempli')
    end

    scenario 'autosave error disables invite buttons', js: true do
      navigate_to_invited_dossier(invite)
      expect(page).to have_current_path(brouillon_dossier_path(dossier))

      # Disconnect the user to trigger an autosave error
      page.driver.with_playwright_page { it.context.clear_cookies }
      fill_in 'Texte obligatoire', with: 'some input'

      expect(page).to have_css('.autosave-status.failed')
      expect(page).to have_button('Vérifier le dossier', disabled: true)
      expect(page).to have_button('Prévenir le titulaire de vos modifications', disabled: true)
    end

    scenario 'opening invite modal after session expired redirects to sign in then back to dossier', js: true do
      log_in(owner)
      navigate_to_brouillon(dossier)

      # Simulate session expiration (e.g. logged out in another tab, or iOS bfcache).
      # Not Warden's logout: it acts on the next request, which can be a test asset
      # (favicon, font) fired by the page instead of the invites modal.
      page.driver.with_playwright_page { it.context.clear_cookies }

      click_on "Inviter une personne à modifier ce dossier"

      expect(page).to have_current_path(new_user_session_path, ignore_query: true)

      # After signing in, the user must come back to the dossier page,
      # not to the orphaned invites modal fragment URL.
      sign_in_with(owner.email, owner.password)
      expect(page).to have_current_path(brouillon_dossier_path(dossier))
    end
  end

  context 'when the dossier is en_construction' do
    let!(:dossier) { create(:dossier, :with_individual, :en_construction, user: owner, procedure: procedure) }

    scenario 'on dossier details, the owner of a dossier can invite another user to collaborate on the dossier', js: true do
      log_in(owner)
      navigate_to_dossier(dossier)

      send_invite_to "user_invite@exemple.fr"

      expect(page).to have_current_path(dossier_path(dossier))
      expect(page).to have_text("Une invitation a été envoyée à user_invite@exemple.fr.")
      expect(page).to have_text("user_invite@exemple.fr")
    end

    scenario 'the confirmation gets the focus and reopens the updated modal right away', js: true do
      log_in(owner)
      navigate_to_dossier(dossier)
      send_invite_to "user_invite@exemple.fr"
      expect(page).to have_css('#flash_messages', focused: true)

      within('#flash_messages') { click_button "inviter une autre personne" }
      expect(page).to have_button("Fermer", focused: true)
      within('#dossier-invites-modal-dialog') { expect(page).to have_text("1 personne invitée") }
      expect(page).to have_field('invite_email', with: '', visible: true)

      accept_confirm { click_on "Révoquer l’accès" }
      expect(page).to have_text("L’autorisation de user_invite@exemple.fr vient d’être révoquée")
      expect(page).to have_css('#flash_messages', focused: true)
    end

    scenario 'an invitation error focuses the email field, which describes the error, at each attempt', js: true do
      create(:invite, dossier:, email: "user_invite@exemple.fr")
      log_in(owner)
      navigate_to_dossier(dossier)

      click_on "Voir les personnes invitées"
      fill_in 'invite_email', with: "user_invite@exemple.fr"

      2.times do
        click_on "Envoyer une invitation"
        expect(page).to have_field('invite_email', focused: true)
      end

      email_field = find_field('invite_email')
      expect(email_field['aria-invalid']).to eq('true')
      expect(find(id: email_field['aria-describedby'])).to have_text("Invitation déjà envoyée")
    end

    context 'as an invited user', js: true do
      before do
        navigate_to_invited_dossier(invite)
        expect(page).to have_current_path(dossier_path(invite.dossier))
      end

      scenario 'an invited user can edit and check for errors' do
        click_on 'Votre dossier'
        click_on 'Modifier le dossier'

        expect(page).not_to have_button('Déposer le dossier')
        expect(page).to have_selector('.invite-cannot-submit')

        fill_in 'Texte obligatoire', with: ''
        click_on 'Vérifier le dossier'

        expect(page).to have_text('Votre dossier contient 1 champ en erreur')
        expect(page).to have_text('Texte obligatoire doit être rempli')

        fill_in 'Texte obligatoire', with: 'Du texte'
        blur
        expect(page).to have_field('Texte obligatoire', with: 'Du texte')
        click_on 'Vérifier le dossier'

        expect(page).to have_text('Le dossier est complet et correctement rempli.')
      end

      it_behaves_like 'the user can send messages to the instructeur'
    end
  end

  describe 'recherche' do
    context "when user has one invited dossier" do
      let!(:dossier) { create(:dossier, :with_individual, :en_construction, user: owner, procedure: procedure) }
      let!(:invite) { create(:invite, user: invited_user, dossier: dossier) }
      before do
        navigate_to_invited_dossier(invite)
        visit dossiers_path
      end

      it "does not have access to search bar" do
        expect(page).not_to have_selector('#q')
      end
    end

    context "when user has multiple invited dossiers" do
      let(:dossier) { create(:dossier, :with_individual, :en_construction, user: owner, procedure: procedure) }
      let!(:dossier_2) { create(:dossier, :with_individual, :with_populated_champs, :en_construction, user: owner, procedure: procedure) }
      let!(:invite_2) { create(:invite, user: invited_user, dossier: dossier_2) }
      let!(:dossier_3) { create(:dossier, :with_individual, :en_construction, user: owner, procedure: procedure) }
      let!(:invite_3) { create(:invite, user: invited_user, dossier: dossier_3) }
      let!(:extra_invited_dossiers) do
        create_list(:dossier, 3, :with_individual, :en_construction, user: owner, procedure: procedure).each do |d|
          create(:invite, user: invited_user, dossier: d)
        end
      end
      before do
        navigate_to_invited_dossier(invite)
        visit dossiers_path
        perform_enqueued_jobs(only: DossierIndexSearchTermsJob)
      end

      it "can search by id and it displays the dossier" do
        within('.user-search-bar__form') do
          page.find_by_id('search').set(dossier.id)
          find('.fr-search-bar .fr-btn').click
        end
        expect(current_path).to eq(dossiers_path)
        expect(page).to have_link(href: %r{/dossiers/#{dossier.id}\b})
      end

      it "can search something inside the dossier and it displays the dossier" do
        within('.user-search-bar__form') do
          page.find_by_id('search').set(dossier_2.public_root_champs.first.value)
          find('.fr-search-bar .fr-btn').click
        end
        expect(current_path).to eq(dossiers_path)
        expect(page).to have_link(href: %r{/dossiers/#{dossier_2.id}\b})
      end
    end
  end

  private

  def log_in(user)
    visit new_user_session_path
    sign_in_with(user.email, user.password)
    expect(page).to have_current_path(dossiers_path)
  end

  def navigate_to_brouillon(dossier)
    expect(page).to have_current_path(dossiers_path)
    click_link(href: brouillon_dossier_path(dossier), match: :first)
    expect(page).to have_current_path(brouillon_dossier_path(dossier))
  end

  def navigate_to_dossier(dossier)
    expect(page).to have_current_path(dossiers_path)
    click_link(href: dossier_path(dossier), match: :first)
    expect(page).to have_current_path(dossier_path(dossier))
  end

  def navigate_to_invited_dossier(invite)
    visit invite_path(invite)
    expect(page).to have_current_path(new_user_session_path)
    sign_in_with(invited_user.email, invited_user.password)
  end

  def send_invite_to(invited_email)
    click_on "Inviter une personne à modifier ce dossier"
    expect(page).to have_button("Envoyer une invitation", visible: true)

    fill_in 'invite_email', with: invited_email
    click_on "Envoyer une invitation"
    expect(page).to have_text("Une invitation a été envoyée à #{invited_email}")
    expect(page).to have_button("Voir les personnes invitées 1", visible: true)
  end
end
