# frozen_string_literal: true

describe 'Contact form', js: true do
  let(:instruction_question) { 'J’ai une question sur l’instruction de mon dossier' }

  scenario 'a question about the review of an application points to the messaging instead of the support' do
    visit contact_path

    expect(page).to have_button('Envoyer le message', disabled: false)

    choose instruction_question, allow_label_click: true

    expect(page).to have_text('utilisez la messagerie de votre dossier')
    expect(page).to have_button('Envoyer le message', disabled: true)
    expect(page).to have_css('[role=status]', text: 'Le bouton « Envoyer le message » est désactivé', visible: :all)

    choose 'Autre sujet', allow_label_click: true

    expect(page).to have_button('Envoyer le message', disabled: false)
    expect(page).to have_css('#card-instruction_info.hidden[aria-hidden="true"]', visible: :hidden)

    choose instruction_question, allow_label_click: true
    click_on 'Accéder à mes dossiers'

    expect(page).to have_current_path(new_user_session_path)
    sign_in_with users.usager.email, users.default_password

    expect(page).to have_current_path(dossiers_path)
  end

  scenario 'a signed in usager sends a question about the review to the messaging of one of their dossiers' do
    login_as users.usager, scope: :user
    procedure_libelle = dossiers.en_construction.procedure.libelle
    visit contact_path

    choose instruction_question, allow_label_click: true
    expect(page).to have_text('votre message et ses pièces jointes seront envoyés dans la messagerie de ce dossier')
    expect(page).to have_link('Le chercher dans la liste de mes dossiers', href: dossiers_path)
    expect(page).to have_css('select#contact_form_dossier_id[required]')

    select "N° #{dossiers.brouillon.id} – #{procedure_libelle}", from: 'Numéro de dossier'
    expect(page).to have_text('La messagerie de ce dossier n’est pas disponible')
    expect(page).to have_link('contact@exemple.fr')
    expect(page).to have_button('Envoyer le message', disabled: true)

    select "N° #{dossiers.en_construction.id} – #{procedure_libelle}", from: 'Numéro de dossier'
    expect(page).to have_button('Envoyer le message', disabled: false)
    expect(page).to have_css('[data-contact-target="messagingUnavailable"]', visible: :hidden)
    fill_in 'Sujet', with: 'Délai'
    fill_in 'Message', with: 'Où en est mon dossier ?'
    click_on 'Envoyer le message'

    expect(page).to have_text('Votre message a été envoyé sur la messagerie de votre dossier.')
    expect(dossiers.en_construction.commentaires.last.body).to include('Où en est mon dossier ?')
  end

  scenario 'the other questions can still be sent' do
    visit contact_path

    fill_in 'Votre adresse électronique', with: 'usager@exemple.fr'
    choose 'Autre sujet', allow_label_click: true
    fill_in 'Sujet', with: 'Bonjour'
    fill_in 'Message', with: 'Un message'
    click_on 'Envoyer le message'

    expect(page).to have_text('Votre message a été envoyé.')
  end
end
