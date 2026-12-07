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
    expect(page).to have_css("##{input[:id]}-aria-live", text: 'Le champ a bien été rempli avec Marie', visible: :all)
    expect(page.evaluate_script('document.activeElement.id')).to eq(input[:id])
    expect(page).to have_button('Marlène')
  end

  context 'when the usager typed in the champ' do
    let(:prenom) { dossier.revision.public_root_type_de_champs.find { it.libelle == 'Prénom' } }

    def saved_value = ChampData.where(dossier_id: dossier.id, stable_id: prenom.stable_id, stream: Dossier::MAIN_STREAM).pick(:value)

    # The delay of production: in test the autosave leaves at once.
    before { allow(Rails.application.config).to receive(:ds_autosave).and_return(debounce_delay: 1_000, status_visible_duration: 500) }

    scenario 'the chosen value replaces the typed one, on screen and in base' do
      visit brouillon_dossier_path(dossier)

      fill_in 'Prénom', with: 'Mar'
      within(suggestions_zone) { click_button 'Marlène' }

      expect(page).to have_field('Prénom', with: 'Marlène')

      # the autosave of « Mar » was pending: it must not leave after the suggestion
      sleep 1.2
      expect(saved_value).to eq('Marlène')
      expect(page).to have_field('Prénom', with: 'Marlène')
    end
  end
end
