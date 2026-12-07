# frozen_string_literal: true

describe 'Champ suggestions from the other dossiers', js: true do
  before_all { seed "cases/champ_suggestions" }

  let(:dossier) { dossiers.suggestions_brouillon }
  let(:title) { 'Utiliser les données de mes autres dossiers' }

  before do
    enable_champ_matching(procedures.suggestions_source, procedures.suggestions_target)
    dossier.build_champ_suggestions!

    stable_id = dossier.revision.public_root_type_de_champs.find { it.libelle == 'Prénom' }.stable_id
    dossier.champ_suggestions.find_by!(stable_id:).dup.update!(position: 2, source_payload: { 'attributes' => { 'value' => 'Marie' } })

    login_as users.usager, scope: :user
    visit brouillon_dossier_path(dossier)
  end

  def suggestions_zone = find("[role='group'][aria-labelledby='#{find_field('Prénom')[:id]}-suggestions-title']")

  scenario 'the zone shows under the label, a click fills the champ and a second click replaces it' do
    input = find_field('Prénom')

    expect(page).to have_css('[role="group"]', text: title)
    expect(input.value).to be_blank

    # The zone comes after the whole label: clicking the expected format still focuses the input.
    date = find_field('Date de naissance')
    date_label = "label[for='#{date[:id]}']"
    expect(page).to have_css("#{date_label} ~ [role='group']")
    find("#{date_label} .fr-hint-text", text: 'Format attendu').click
    expect(page.evaluate_script('document.activeElement.id')).to eq(date[:id])

    within(suggestions_zone) { click_button 'Marlène' }

    expect(page).to have_field('Prénom', with: 'Marlène')
    expect(page).to have_css("##{input[:id]}-aria-live[aria-live='polite']", text: 'Le champ a bien été rempli', visible: :all)
    expect(page.evaluate_script('document.activeElement.id')).to eq(input[:id])

    # The zone stays, with the same values and no mark on the chosen one.
    expect(page).to have_css('[role="group"]', text: title)
    expect(page).to have_button('Marlène')
    expect(page).to have_button('Marie')

    within(suggestions_zone) { click_button 'Marie' }

    expect(page).to have_field('Prénom', with: 'Marie')
    expect(page.evaluate_script('document.activeElement.id')).to eq(input[:id])
    expect(page).to have_button('Marlène')
  end
end
