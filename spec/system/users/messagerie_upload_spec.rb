# frozen_string_literal: true

describe 'Messagerie upload PJ', js: true do
  let(:procedure) { procedures.individual }
  let(:dossier) { dossiers.en_construction }

  def open_messagerie_form
    click_on 'Nouveau message'
    expect(page).to have_css('.message-textarea', visible: true, wait: 5)
  end

  describe 'usager' do
    before { login_as users.usager, scope: :user }

    scenario 'envoie un message avec une pièce jointe' do
      visit dossier_path(dossier)
      click_on 'Messagerie'

      expect(page).to have_content(commentaires.from_instructeur.body)
      open_messagerie_form

      fill_in 'commentaire_body', with: 'Bonjour, ci-joint mon justificatif'
      attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/piece_justificative_0.pdf')
      expect(page).to have_text('piece_justificative_0.pdf')

      # Test de suppression (la messagerie n'upload pas en direct, le fichier est géré en JS)
      click_on 'Supprimer le fichier'
      expect(page).not_to have_text('piece_justificative_0.pdf')
      expect(page).to have_button('Envoyer le message', disabled: false)

      # Re-upload
      attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/piece_justificative_0.pdf')
      expect(page).to have_text('piece_justificative_0.pdf')

      click_on 'Envoyer le message'

      expect(page).to have_text('Bonjour, ci-joint mon justificatif')
      expect(dossier.commentaires.last.piece_jointe).to be_attached
    end

    scenario 'active l’envoi avec du texte ou une pièce jointe et permet d’envoyer uniquement la pièce' do
      visit messagerie_dossier_path(dossier)
      open_messagerie_form

      expect(page).to have_button('Envoyer le message', disabled: true)
      fill_in 'Votre message', with: 'Bonjour'
      expect(page).to have_button('Envoyer le message', disabled: false)
      fill_in 'Votre message', with: '   '
      expect(page).to have_button('Envoyer le message', disabled: true)
      expect(page).to have_no_css('#commentaire-body-error')

      fill_in 'Votre message', with: ''
      attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/RIB.pdf')
      expect(page).to have_button('Envoyer le message', disabled: false)
      click_on 'Supprimer le fichier'
      expect(page).to have_button('Envoyer le message', disabled: true)

      attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/RIB.pdf')
      click_on 'Envoyer le message'

      expect(page).to have_css('#commentaire-list', text: 'RIB.pdf')
      expect(dossier.commentaires.last.body).to be_blank
    end

    scenario 'keeps the files already selected and lets remove them one by one' do
      visit messagerie_dossier_path(dossier)
      open_messagerie_form

      fill_in 'commentaire_body', with: 'Mes justificatifs'
      attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/piece_justificative_0.pdf')
      attach_file('Pièce jointe', [Rails.root + 'spec/fixtures/files/RIB.pdf', Rails.root + 'spec/fixtures/files/Contrat.pdf'])

      within('[data-file-input-reset-target="fileList"]') do
        expect(page).to have_text('piece_justificative_0.pdf')
        expect(page).to have_text('RIB.pdf')
        expect(page).to have_text('Contrat.pdf')

        find('li', text: 'RIB.pdf').click_on('Supprimer le fichier')
        expect(page).not_to have_text('RIB.pdf')
        expect(find('li', text: 'Contrat.pdf')).to have_button('Supprimer le fichier', focused: true)
      end

      click_on 'Envoyer le message'

      expect(page).to have_text('Mes justificatifs')
      expect(dossier.commentaires.last.piece_jointe.map { it.filename.to_s }).to contain_exactly('piece_justificative_0.pdf', 'Contrat.pdf')
    end
  end

  describe 'instructeur' do
    before { login_as instructeurs.default.user, scope: :user }

    scenario 'envoie un message avec une pièce jointe' do
      visit instructeur_dossier_path(procedure, dossier)
      click_on 'Messagerie'

      expect(page).to have_content(commentaires.from_usager.body)
      open_messagerie_form
      expect(page).to have_button('Envoyer le message', disabled: true)
      expect(page).to have_css('.split-button-toggle:disabled')

      fill_in 'commentaire_body', with: 'Merci de consulter le document ci-joint'
      expect(page).to have_css('.split-button-toggle:enabled')
      attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/piece_justificative_0.pdf')
      expect(page).to have_text('piece_justificative_0.pdf')

      # Test de suppression (la messagerie n'upload pas en direct, le fichier est géré en JS)
      click_on 'Supprimer le fichier'
      expect(page).not_to have_text('piece_justificative_0.pdf')

      # Re-upload
      attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/piece_justificative_0.pdf')
      expect(page).to have_text('piece_justificative_0.pdf')

      click_on 'Envoyer le message'

      expect(page).to have_text('Merci de consulter le document ci-joint')
      expect(dossier.commentaires.last.piece_jointe).to be_attached
    end
  end

  describe 'expert' do
    scenario 'envoie une pièce jointe seule' do
      login_as users.expert, scope: :user
      visit messagerie_expert_avis_path(procedure, avis.pending)
      open_messagerie_form

      expect(page).to have_button('Envoyer le message', disabled: true)
      attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/RIB.pdf')
      click_on 'Envoyer le message'

      expect(page).to have_css('#commentaire-list', text: 'RIB.pdf')
    end
  end
end
