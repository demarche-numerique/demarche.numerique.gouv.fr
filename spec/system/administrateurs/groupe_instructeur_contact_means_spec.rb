# frozen_string_literal: true

describe 'Contact means of a groupe instructeur', js: true do
  before_all { seed "cases/routage" }

  let(:procedure) { procedures.routee }
  let(:groupe_instructeur) { procedure.groupe_instructeurs.find_by!(label: "deuxième groupe") }

  before { login_as administrateurs.default.user, scope: :user }

  scenario 'each checked mean reveals its field' do
    visit new_admin_procedure_groupe_instructeur_contact_information_path(procedure, groupe_instructeur)

    fill_in 'Nom du service', with: 'Secrétariat'
    fill_in 'Téléphone', with: '01 23 45 67 89'
    fill_in 'Horaires', with: 'Du lundi au vendredi'
    fill_in 'Adresse postale', with: '1 rue de l’Exemple, 75001 Paris'
    expect(page).not_to have_field('Lien vers une page ou formulaire de contact', visible: true)

    click_on 'Enregistrer'
    expect(page).to have_text('Cochez au moins un moyen de contact')

    check 'Par une page ou un formulaire de contact en ligne', allow_label_click: true
    fill_in 'Lien vers une page ou formulaire de contact', with: 'https://exemple.gouv.fr/contact'
    check 'Par adresse électronique', allow_label_click: true
    fill_in 'Adresse électronique', with: 'contact@exemple.gouv.fr'
    uncheck 'Par adresse électronique', allow_label_click: true
    expect(page).not_to have_field('Adresse électronique', visible: true)

    click_on 'Enregistrer'
    expect(page).to have_link('https://exemple.gouv.fr/contact')
    contact_information = groupe_instructeur.reload.contact_information
    expect(contact_information.contact_link).to eq('https://exemple.gouv.fr/contact')
    expect(contact_information.email).to be_nil
  end
end
