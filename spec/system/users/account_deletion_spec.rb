# frozen_string_literal: true

describe 'Deleting my account', js: true do
  let(:password) { users.default_password }
  let(:user) { create(:user, password:) }
  let!(:decided) { create(:dossier, :accepte, user:) }

  scenario 'I delete my account from my profile and land signed out on the home page' do
    visit new_user_session_path
    sign_in_with(user.email, password)

    visit profil_path
    open_dsfr_modal('#account-deletion-modal') { click_on 'Supprimer mon compte' }

    within('#account-deletion-modal') do
      expect(page).to have_text('Votre dossier traité reste conservé par l’administration')
      click_on 'Confirmer la suppression de mon compte'
    end

    expect(page).to have_current_path(root_path)
    expect(page).to have_text('Votre compte a bien été supprimé')
    expect(User.find_by(id: user.id)).to be_nil
    expect(decided.reload.user_id).to be_nil
  end
end
