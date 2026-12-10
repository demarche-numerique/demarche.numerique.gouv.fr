# frozen_string_literal: true

describe 'Dossier actions panel', js: true do
  let(:dossier) { dossiers.en_construction }

  before { login_as users.usager, scope: :user }

  it 'opens the actions of a dossier from the list' do
    visit dossiers_path

    within("#dossier_#{dossier.id}") { click_on 'Actions' }

    within('#dossier-actions-modal') do
      expect(page).to have_link('Modifier le dossier', href: modifier_dossier_path(dossier))
      click_on 'Transférer le dossier'
    end

    expect(page).to have_current_path(transferer_dossier_path(dossier))
  end
end
