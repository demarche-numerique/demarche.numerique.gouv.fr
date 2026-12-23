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

  # Named by its title then the libellé of the champ: tabbing to a value says which champ it fills.
  def suggestions_zone = find("[role='group'][aria-labelledby='#{find_field('Prénom')[:id]}-suggestions-title #{find("label", text: 'Prénom')[:id]}']")

  scenario 'the zone shows under the label, a click fills the champ and a second click replaces it' do
    input = find_field('Prénom')

    expect(page).to have_css('[role="group"]', text: title)
    expect(input.value).to be_blank

    # The zone sits between the label and the automatic hints, which the input still points to.
    date = find_field('Date de naissance')
    hints = find("label[for='#{date[:id]}'] + [role='group'] + .fr-hint-text", text: 'Format attendu')
    expect(date['aria-describedby'].split).to include(hints[:id])
    date['aria-describedby'].split.each { expect(page).to have_css("##{it}", visible: :all) }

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

  scenario 'the focus stays on the champ the usager moved to before the response' do
    input = find_field('Prénom')
    email = find_field('Adresse électronique')
    button = within(suggestions_zone) { find_button('Marlène') }

    page.execute_script('arguments[0].click(); arguments[1].focus()', button, email)

    expect(page).to have_field('Prénom', with: 'Marlène')
    expect(page).to have_css("##{input[:id]}-aria-live", text: 'Le champ a bien été rempli', visible: :all)
    expect(page.evaluate_script('document.activeElement.id')).to eq(email[:id])
  end

  scenario 'the button validates the dossier like an autosave (ineligibility alert)' do
    validated = nil
    allow_any_instance_of(Users::DossiersController).to receive(:accept_suggestion).and_wrap_original do |original|
      validated = original.receiver.params[:validate]
      original.call
    end

    within(suggestions_zone) { click_button 'Marlène' }

    expect(page).to have_field('Prénom', with: 'Marlène')
    expect(validated).to eq('true')
  end

  scenario 'a value no longer offered is announced, and the focus goes to the champ the zone left' do
    input = find_field('Prénom')
    dossiers.suggestions_source.update_columns(hidden_by_user_at: Time.current)

    within(suggestions_zone) { click_button 'Marlène' }

    expect(page).to have_css("##{input[:id]}-aria-live", text: 'Le champ n’a pas pu être rempli', visible: :all)
    expect(page).to have_no_css("##{input[:id]}-suggestions")
    expect(page.evaluate_script('document.activeElement.id')).to eq(input[:id])
    expect(input.value).to be_blank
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

    scenario 'a value typed while the suggestion is saved wins, on screen and in base' do
      visit brouillon_dossier_path(dossier)

      input = find_field('Prénom')
      button = within(suggestions_zone) { find_button('Marlène') }

      page.execute_script(<<~JS, button, input)
        arguments[0].click();
        arguments[1].value = 'Mathilde';
        arguments[1].dispatchEvent(new Event('input', { bubbles: true }));
      JS

      expect(page).to have_css("##{input[:id]}-aria-live", text: 'Le champ a bien été rempli', visible: :all)
      expect(page).to have_field('Prénom', with: 'Mathilde')
      wait_until { saved_value == 'Mathilde' }
    end

    scenario 'the chosen value wins over an autosave already sent' do
      visit brouillon_dossier_path(dossier)

      fill_in 'Prénom', with: 'Mar'
      wait_until { saved_value == 'Mar' }
      within(suggestions_zone) { click_button 'Marlène' }

      expect(page).to have_field('Prénom', with: 'Marlène')
      expect(page).to have_css("##{find_field('Prénom')[:id]}-aria-live", text: 'Le champ a bien été rempli', visible: :all)
      expect(saved_value).to eq('Marlène')
    end
  end
end
