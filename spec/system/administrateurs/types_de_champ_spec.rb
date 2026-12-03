# frozen_string_literal: true

describe 'As an administrateur I can edit types de champ', js: true do
  include ActionView::RecordIdentifier

  let(:administrateur) { procedure.administrateurs.first }
  let(:estimated_duration_visible) { true }
  let(:procedure) { create(:procedure, estimated_duration_visible:) }

  before do
    login_as administrateur.user, scope: :user
    visit champs_admin_procedure_path(procedure)
  end

  context "procedure is for individual" do
    let(:procedure) { create(:procedure, for_individual: true) }

    scenario "warn about fields already present in identity steps" do
      expect(page).to have_content("Les informations suivantes concernant le demandeur sont déjà renseignées dans la première étape Identité du formulaire :")
      expect(page).to have_content("Il est donc inutile de les redemander dans d’autres champs du formulaire.")
      expect(page).not_to have_content("Le Numéro SIRET concernant le demandeur est déjà renseigné dans la première étape Identification du formulaire.")
    end
  end

  context "procedure is not for individual" do
    scenario "warn about fields already present in identity steps" do
      expect(page).to have_content("Le Numéro SIRET concernant le demandeur est déjà renseigné dans la première étape Identification du formulaire.")
      expect(page).to have_content("Il est donc inutile de les redemander dans d’autres champs du formulaire.")
      expect(page).not_to have_content("Les informations suivantes concernant le demandeur sont déjà renseignées dans la première étape Identité du formulaire :")

      expect(page).to have_content("Il est donc inutile de les redemander dans d’autres champs du formulaire. ")
      within '.fr-callout' do
        click_button "Liste des informations remontées"
      end
      expect(page).to have_content("Informations complémentaires au champ Numéro SIRET")
      expect(page).to have_content("Entreprise raison sociale")
    end
  end

  context 'on a procedure where the condition of a header section hides its title only' do
    let(:procedure) { create(:procedure, section_conditions_enabled: false, public_type_de_champs: [{ type: :header_section, level: 1 }, { type: :text }]) }

    scenario 'the administrateur has it apply to the whole section, for good' do
      expect(page).to have_css('.fr-notice--warning', text: 'ne masque que le titre')

      open_dsfr_modal('#enable-section-conditions') { click_on 'En savoir plus' }
      click_on 'Appliquer les conditions des titres à leur section'

      expect(page).to have_content('s’applique désormais à toute sa section')
      expect(page).to have_no_css('.fr-notice--warning', text: 'ne masque que le titre')
      expect(procedure.reload).to be_section_conditions_enabled
    end
  end

  scenario "adding a new champ" do
    add_champ
    open_champ_properties

    fill_in 'Libellé du champ', with: 'libellé de champ'
    expect(page).to have_content('Formulaire enregistré')
  end

  scenario "adding a piece justificative template" do
    add_champ
    open_champ_properties
    select_type_de_champ('Pièce à joindre')
    open_champ_properties_tab('Options')

    find('.attachment-field input[type=file]').attach_file(Rails.root + 'spec/fixtures/files/file.pdf')

    # Expect the files to be uploaded immediately
    expect(page).to have_text('file.pdf')

    # Verify attachment is persisted in database
    tdc = procedure.active_revision.public_root_type_de_champs.first
    wait_until { tdc.reload.piece_justificative_template.attached? }
    expect(tdc.piece_justificative_template).to be_attached
    expect(tdc.piece_justificative_template.filename.to_s).to eq('file.pdf')

    # Test deleting the template
    click_on 'Supprimer le fichier file.pdf'
    expect(page).not_to have_button('Supprimer le fichier file.pdf')
    wait_until { !tdc.reload.piece_justificative_template.attached? }
    expect(tdc.piece_justificative_template.attached?).to be(false)
  end

  context "with an explication champ" do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :explication }]) }

    scenario "adding a notice explicative" do
      open_champ_properties(tab: 'Options')
      expect(page).to have_text('Notice explicative')

      find('.attachment-field input[type=file]').attach_file(Rails.root + 'spec/fixtures/files/file.pdf')

      expect(page).to have_text('file.pdf')

      tdc = procedure.active_revision.public_root_type_de_champs.first
      wait_until { tdc.reload.notice_explicative.attached? }
      expect(tdc.notice_explicative).to be_attached

      # Test de suppression
      click_on 'Supprimer le fichier file.pdf'

      wait_until { !tdc.reload.notice_explicative.attached? }
      expect(tdc.notice_explicative.attached?).to be(false)
    end
  end

  context "with a drop_down_list champ" do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :drop_down_list, libelle: 'Choix de dessert' }]) }

    scenario "importing a CSV referentiel" do
      expect(page).to have_text('Choix de dessert')
      open_champ_properties('Choix de dessert', tab: 'Options')

      # Click on "Import référentiel" radio button
      find('label', text: 'Import référentiel').click
      expect(page).to have_text('Fichier de référentiel à importer (CSV)')

      # Upload CSV file
      tdc = procedure.active_revision.public_root_type_de_champs.first
      file_input = find("##{dom_id(tdc, :import_referentiel)}", visible: :all)
      file_input.attach_file(Rails.root.join('spec/fixtures/files/modele-import-referentiel.csv'))

      # Wait for referentiel to be created
      wait_until { tdc.reload.referentiel.present? }

      expect(page).to have_text('3 options importées')
      expect(page).to have_text('modele-import-referentiel.csv')

      # Verify referentiel was created correctly
      referentiel = tdc.referentiel
      expect(referentiel).to be_a(Referentiels::CsvReferentiel)
      expect(referentiel.items.count).to eq(3)
      expect(referentiel.headers).to eq(['Dessert', 'Poids (g)', 'Calorie (kcal)'])
    end
  end

  scenario "adding multiple champs" do
    # Champs are created when clicking the 'Add field' button
    add_champ
    within(find('.type-de-champ-add-button', match: :first)) {
      add_champ
    }
    within(find('.type-de-champ-add-button', match: :first)) {
      add_champ
    }

    # Champs are automatically saved
    expect(page).to have_button('Ajouter un champ', disabled: false)
    page.refresh
    expect(page).to have_selector('.type-de-champ-card', count: 3)

    # Multiple champs can be edited
    open_champ_properties(at: 1)
    fill_in 'Libellé du champ', with: 'libellé de champ 0'
    open_champ_properties(at: 2)
    fill_in 'Libellé du champ', with: 'libellé de champ 1'
    expect(page).to have_content('Formulaire enregistré')
    close_champ_properties
    expect(page).to have_css('.type-de-champ-preview__libelle', text: 'libellé de champ 0')
    expect(page).to have_css('.type-de-champ-preview__libelle', text: 'libellé de champ 1')

    # Champs can be deleted
    within champ_card(at: 3) do
      accept_alert do
        click_on 'Supprimer'
      end
    end
    expect(page).to have_selector('.type-de-champ-card', count: 2)

    open_champ_properties(at: 2)
    fill_in 'Libellé du champ', with: 'edited libellé de champ 1'
    expect(page).to have_content('Formulaire enregistré')
    expect(page).to have_selector('.type-de-champ-card', count: 2)

    wait_until { root_libelles == ['libellé de champ 0', 'edited libellé de champ 1'] }
    page.refresh
    expect(page).to have_selector('.type-de-champ-card', count: 2)
  end

  scenario "removing champs" do
    add_champ
    hide_autonotice_message

    open_champ_properties
    fill_in 'Libellé du champ', with: 'libellé de champ'
    expect(page).to have_content('Formulaire enregistré')
    wait_until { root_libelles == ['libellé de champ'] }

    page.refresh

    accept_alert do
      click_on 'Supprimer'
    end
    expect(page).to have_content('Formulaire enregistré')
    expect(page).to have_no_selector('.type-de-champ-card')
    page.refresh

    expect(page).to have_no_selector('.type-de-champ-card')
  end

  scenario "adding an invalid champ" do
    add_champ
    hide_autonotice_message

    open_champ_properties
    fill_in 'Libellé du champ', with: ''
    fill_in 'Description du champ (optionnel)', with: 'description du champ'
    expect(page).to have_no_text(:visible, 'Formulaire enregistré')

    fill_in 'Libellé du champ', with: 'libellé de champ'
    expect(page).to have_text('Formulaire enregistré')
  end

  # Regression guards for the autosave of the drawer. The test debounce is 0,
  # so each scenario first builds two named champs, then reloads the page with
  # a real debounce so the typed value is still unsent when the properties are
  # rendered again, or when the drawer moves on to another champ.
  def two_champs_with_a_slow_autosave
    add_champ
    hide_autonotice_message
    open_champ_properties(at: 1)
    fill_in 'Libellé du champ', with: 'premier champ'
    close_champ_properties
    within(find('.type-de-champ-add-button', match: :first)) { add_champ }
    open_champ_properties(at: 2)
    fill_in 'Libellé du champ', with: 'second champ'
    wait_until { root_libelles == ['premier champ', 'second champ'] }

    allow(Rails.application.config).to receive(:ds_autosave).and_return(debounce_delay: 2_000, status_visible_duration: 500)
    page.refresh
    expect(page).to have_selector('.type-de-champ-card', count: 2)
  end

  def root_libelles
    procedure.active_revision.reload.public_root_type_de_champs.map(&:libelle)
  end

  def root_tdc(libelle)
    procedure.active_revision.reload.public_root_type_de_champs.find { it.libelle == libelle }
  end

  scenario "saving a champ while its properties hold an unsaved value" do
    two_champs_with_a_slow_autosave

    open_champ_properties('premier champ')
    # a new champ is mandatory by default: unchecking is what triggers a save
    uncheck 'Champ obligatoire', allow_label_click: true
    fill_in 'Description du champ (optionnel)', with: 'description en cours de saisie'

    wait_until { !root_tdc('premier champ').mandatory? }
    expect(page).to have_field('Description du champ (optionnel)', with: 'description en cours de saisie')
    wait_until { root_tdc('premier champ').description == 'description en cours de saisie' }
  end

  scenario "moving on to another champ while the drawer holds an unsaved value" do
    two_champs_with_a_slow_autosave

    open_champ_properties('premier champ')
    fill_in 'Description du champ (optionnel)', with: 'description en cours de saisie'
    open_champ_properties('second champ')

    expect(page).to have_field('Libellé du champ', with: 'second champ')
    wait_until { root_tdc('premier champ').description == 'description en cours de saisie' }
    expect(root_tdc('second champ').description).to be_blank
  end

  scenario "adding a repetition champ" do
    add_champ
    hide_autonotice_message

    open_champ_properties
    select_type_de_champ('Bloc répétable')
    fill_in 'Libellé du champ', with: 'libellé de champ'

    expect(page).to have_content('Formulaire enregistré')
    # The notice alone is not a reliable sync point; poll the DB so the
    # refresh can't race the in-flight saves.
    wait_until do
      tdc = procedure.active_revision.reload.public_root_type_de_champs.first
      tdc&.repetition? && tdc.libelle == 'libellé de champ'
    end
    page.refresh

    within('.type-de-champ-card__children') { add_champ }
    # the champ of the repetition, named after its type
    open_champ_properties('Texte court')
    fill_in 'Libellé du champ', with: 'libellé de champ 1'

    expect(page).to have_content('Formulaire enregistré')
    close_champ_properties
    expect(page).to have_selector('.type-de-champ-card', count: 2)

    # after the repetition
    within('.types-de-champ-editor > ul > li:nth-child(1) > .type-de-champ-add-button') { add_champ }

    open_champ_properties(at: 2)
    select_type_de_champ('Bloc répétable')
    fill_in 'Libellé du champ', with: 'libellé de champ 2'
    close_champ_properties

    expect(page).to have_selector('.type-de-champ-card', count: 3)
    expect(page).to have_css('.type-de-champ-preview__libelle', text: 'libellé de champ 2')
  end

  scenario "adding a carte champ" do
    add_champ
    hide_autonotice_message

    open_champ_properties
    select_type_de_champ('Carte')
    # Wait for the type-switch re-render to actually land in the DOM (the tab
    # of the options of a carte) before filling the shared "Libellé" input. A
    # DB poll only proves the server committed; the morph can still be in
    # flight and rebuild the input we just typed into, dropping the keystroke
    # autosave (an empty libellé is saved).
    expect(page).to have_css('[role=tab]', exact_text: 'Options')

    fill_in 'Libellé du champ', with: 'Libellé de champ carte', fill_options: { clear: :backspace }
    open_champ_properties_tab('Options')
    check 'Cadastres'
    expect(page).to have_content('Formulaire enregistré')

    # Autosaves are serialized and coalesced client-side, so the last save
    # carries the whole form; poll for it before refreshing away.
    wait_until do
      tdc = procedure.active_revision.reload.public_root_type_de_champs.first
      tdc&.libelle == 'Libellé de champ carte' && tdc.layer_enabled?(:cadastres)
    end

    page.refresh
    preview_window = window_opened_by { click_on 'Prévisualiser le formulaire' }
    within_window(preview_window) do
      expect(page).to have_content('Libellé de champ carte')
      expect(page).to have_content('Ajouter un point sur la carte')
      fill_in 'Ajouter un point sur la carte', with: "48°52'27\"N 002°54'32\"E"
      click_on 'Ajouter le point avec les coordonnées saisies sur la carte'
    end
  end

  scenario "adding a dropdown champ" do
    add_champ
    hide_autonotice_message

    open_champ_properties
    select_type_de_champ('Choix simple')

    # the tab of the options only exists once the type-switch re-render has
    # landed, so opening it also synchronizes on the morph.
    open_champ_properties_tab('Options')
    fill_in 'Options de la liste', with: 'Un menu', fill_options: { clear: :backspace }
    check "Proposer une option « autre » avec un texte libre"
    expect(page).to have_content('Formulaire enregistré')

    # Autosaves are serialized and coalesced client-side, so the last save
    # carries the whole form; poll for it before refreshing away.
    wait_until do
      tdc = procedure.active_revision.reload.public_root_type_de_champs.first
      tdc&.drop_down_options == ['Un menu'] && tdc.drop_down_other == "1"
    end

    page.refresh

    expect(page).to have_content('Un menu')
  end

  scenario "adding a number champ accepting decimals" do
    add_champ
    hide_autonotice_message

    open_champ_properties
    select_type_de_champ('Nombre')
    open_champ_properties_tab('Options')
    check 'Ce nombre peut comprendre des chiffres après la virgule (décimal)', allow_label_click: true
    expect(page).to have_content('Formulaire enregistré')

    wait_until { procedure.active_revision.reload.public_root_type_de_champs.first&.decimal_number? }

    page.refresh

    expect(page).to have_css('.type-de-champ-card .fr-message--info', text: 'Ce nombre peut comprendre des chiffres après la virgule (décimal)')
    open_champ_properties(tab: 'Options')
    expect(page).to have_checked_field('Ce nombre peut comprendre des chiffres après la virgule (décimal)')
  end

  scenario "adding a date champ with a time" do
    add_champ
    hide_autonotice_message

    open_champ_properties
    select_type_de_champ('Date')
    open_champ_properties_tab('Options')
    check 'Cette date comprend aussi un horaire (date et heure)', allow_label_click: true
    expect(page).to have_content('Formulaire enregistré')

    wait_until { procedure.active_revision.reload.public_root_type_de_champs.first&.datetime? }

    page.refresh

    open_champ_properties(tab: 'Options')
    expect(page).to have_checked_field('Cette date comprend aussi un horaire (date et heure)')
  end

  context "estimated duration visible" do
    scenario "displaying the estimated fill duration" do
      # It doesn't display anything when there are no champs
      expect(page).not_to have_content('Durée de remplissage estimée')

      # It displays the estimate when adding a new champ
      add_champ
      open_champ_properties
      select_type_de_champ('Pièce à joindre')
      expect(page).to have_content('Durée de remplissage estimée : 3 min')

      # It updates the estimate when updating the champ
      uncheck 'Champ obligatoire', allow_label_click: true
      expect(page).to have_content('Durée de remplissage estimée : 2 min')

      # It updates the estimate when removing the champ
      close_champ_properties
      accept_alert do
        click_on 'Supprimer'
      end
      expect(page).not_to have_content('Durée de remplissage estimée')
    end
  end

  context "estimated duration not visible" do
    let(:estimated_duration_visible) { false }

    scenario "hide the estimated fill duration" do
      # It doesn't display anything when there are no champs
      expect(page).not_to have_content('Durée de remplissage estimée')

      # It displays the estimate when adding a new champ
      add_champ
      open_champ_properties
      select_type_de_champ('Pièce à joindre')
      expect(page).to have_css('h2', text: 'Propriétés du champ « Pièce à joindre »')
      expect(page).not_to have_content('Durée de remplissage estimée')
    end
  end

  context 'header section' do
    scenario 'with public tdc, having invalid order, it pops up errors summary' do
      add_champ
      open_champ_properties
      select_type_de_champ('Titre de section')
      wait_until { procedure.reload.active_revision.public_root_type_de_champs.first&.type_champ == TypeDeChamp.type_champs.fetch(:header_section) }
      first_header = procedure.active_revision.public_root_type_de_champs.first
      open_champ_properties_tab('Options')
      select('Titre de niveau 1', from: dom_id(first_header, :header_section_level))
      close_champ_properties

      within(find('.type-de-champ-add-button', match: :first)) {
        add_champ
      }

      wait_until { procedure.reload.active_revision.public_root_type_de_champs.count == 2 }
      second_header = procedure.active_revision.public_root_type_de_champs.last
      open_champ_properties(at: 2)
      select_type_de_champ('Titre de section')
      wait_until { procedure.reload.active_revision.public_root_type_de_champs.last&.type_champ == TypeDeChamp.type_champs.fetch(:header_section) }
      open_champ_properties_tab('Options')
      select('Titre de niveau 2', from: dom_id(second_header, :header_section_level))
      wait_until { procedure.reload.active_revision.public_root_type_de_champs.last.header_section_level_value == 2 }
      close_champ_properties

      within(".types-de-champ-block li:first-child") do
        accept_alert do
          click_on 'Supprimer'
        end
      end
      expect(page).to have_content("devrait être précédé d’un titre de niveau 1")

      # check summary refresh
      procedure.reload.active_revision.private_root_type_de_champs.each do |header_section|
        expect(page).to have_link(header_section.libelle)
      end
    end
  end

  context 'with header sections' do
    let(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :header_section, level: 1, libelle: 'Identité' },
        { type: :text, libelle: 'Nom' },
        { type: :header_section, level: 1, libelle: 'Projet' },
        { type: :header_section, level: 2, libelle: 'Budget' },
      ])
    end

    scenario 'each one shows the number the form gives it, whatever the edit' do
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: '1. Identité')
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: '2. Projet')
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: '2.1. Budget')

      # so do the places a type de champ moves to
      move_select = "##{dom_id(procedure.draft_revision.public_root_type_de_champs.second, :move_and_morph)}"
      find(move_select).click
      expect(find(move_select).all('option').map(&:text)).to eq(['2 - Nom', '----- 2. Projet -----', '----- 2.1. Budget -----'])

      # a number of its own on one of them: the form numbers none
      open_champ_properties('Budget')
      fill_in 'Libellé du champ', with: '3. Budget'
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: '3. Budget', visible: :all)
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: 'Identité', visible: :all)
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: 'Projet', visible: :all)

      fill_in 'Libellé du champ', with: 'Budget'
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: '2.1. Budget', visible: :all)
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: '1. Identité', visible: :all)
      close_champ_properties

      within(champ_card('Identité')) { accept_alert { click_on 'Supprimer' } }
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: '1. Projet')
      expect(page).to have_css('.type-de-champ-preview__title', exact_text: '1.1. Budget')
    end
  end

  context 'move and morph' do
    let(:procedure) { create(:procedure, public_type_de_champs: tdcs) }
    let!(:initial_first_type_de_champ) { procedure.draft_revision.public_root_type_de_champs[0] }
    let!(:initial_second_type_de_champ) { procedure.draft_revision.public_root_type_de_champs[1] }
    let!(:initial_third_type_de_champ) { procedure.draft_revision.public_root_type_de_champs[2] }

    context 'with root champs' do
      let(:tdcs) do
        [
          { type: :text, libelle: 'first_tdc' },
          { type: :text, libelle: 'middle_tdc' },
          { type: :text, libelle: 'last_tdc' },
        ]
      end
      let(:initial_first_selector) { "##{ActionView::RecordIdentifier.dom_id(initial_first_type_de_champ, :move_and_morph)}" }

      scenario 'root select is empty by default' do
        # at first, select only contains the current type de champ
        expect(page).to have_selector("#{initial_first_selector} option", count: 1)
        expect(page.find(initial_first_selector).all("option").first.value.to_s).to eq(initial_first_type_de_champ.stable_id.to_s)
      end

      scenario 'when select is focused, it seeds its options' do
        # once clicked, the select is updated with root champs options only, preselected on the current one and have nice libelles
        page.find(initial_first_selector).click
        expect(page).to have_selector("#{initial_first_selector} option", count: 3)
        expect(page.find(initial_first_selector).find("option[selected]").value.to_s).to eq(initial_first_type_de_champ.stable_id.to_s)
        expect(page.find(initial_first_selector).all("option").map(&:text)).to match_array(['1 - first_tdc', '2 - middle_tdc', '3 - last_tdc'])

        # after the one above is where it is already: not listed
        middle_selector = "##{ActionView::RecordIdentifier.dom_id(initial_second_type_de_champ, :move_and_morph)}"
        page.find(middle_selector).click
        expect(page).to have_selector("#{middle_selector} option", count: 2)
        expect(page.find(middle_selector).all("option").map(&:text)).to eq(['2 - middle_tdc', '3 - last_tdc'])

        # renaming a tdc renames it's option
        open_champ_properties('first_tdc')
        fill_in 'Libellé du champ', with: 'renamed'
        wait_until { initial_first_type_de_champ.reload.libelle == 'renamed' }
        # wait until turbo response
        expect(page).to have_text('Formulaire enregistré')
        close_champ_properties
        page.find(initial_first_selector).click
        expect(page).to have_css("#{initial_first_selector} option", count: 3)
        expect(page.find(initial_first_selector).all("option").map(&:text)).to match_array(['1 - renamed', '2 - middle_tdc', '3 - last_tdc'])
      end

      scenario 'when select is changed, it moves the type de champ' do
        page.find(initial_first_selector).click # seeds
        page.find(initial_first_selector).select(initial_third_type_de_champ.libelle)
        wait_until do
          procedure.reload.draft_revision.public_root_type_de_champs.last.libelle == initial_first_type_de_champ.libelle
        end
        # wait until turbo response
        expect(page).to have_text('Formulaire enregistré')

        # check reorder worked on backend
        reordered_type_de_champs = [initial_second_type_de_champ, initial_third_type_de_champ, initial_first_type_de_champ]
        expect(procedure.reload.draft_revision.public_root_type_de_champs.map(&:stable_id)).to eq(reordered_type_de_champs.map(&:stable_id))

        # check reorder rerendered champ component between target->destination
        reordered_type_de_champs.each_with_index do |type_de_champ, position|
          expect(page).to have_selector("##{ActionView::RecordIdentifier.dom_id(type_de_champ, :type_de_champ_editor)} .type-de-champ-card__position", text: position + 1)
        end
      end
    end

    context 'with repetition champs' do
      let(:tdcs) do
        [
          { type: :text, libelle: 'root_first_tdc' },
          {
            type: :repetition,
            libelle: 'root_second_tdc',
            children: [
              { type: :text, libelle: 'child_first_tdc' },
              { type: :text, libelle: 'child_second_tdc' },
            ],
          },
          { type: :text, libelle: 'root_thrid_tdc' },
        ]
      end
      let(:children) { procedure.draft_revision.type_de_champs.filter(&:in_repetition?) }
      let(:first_child_selector) { "##{ActionView::RecordIdentifier.dom_id(children.first, :move_and_morph)}" }

      scenario 'first child of repetition select is empty by default' do
        expect(page).to have_selector("#{first_child_selector} option", count: 1)
        expect(page.find(first_child_selector).all("option").first.value.to_s).to eq(children.first.stable_id.to_s)
      end

      scenario 'when first child select is focused, seed with repetition only tdcs' do
        page.find(first_child_selector).click
        expect(page).to have_selector("#{first_child_selector} option", count: 2)

        opts = page.find(first_child_selector).all("option").map(&:text)
        expect(opts).to match_array(children.map { "#{_1.position + 1} - #{_1.libelle}" })
      end

      scenario 'when first child select is changed, move champ in repetition' do
        page.find(first_child_selector).click
        expect(children.first.position).to eq(0)
        page.find(first_child_selector).select(children.last.libelle)
        # check reorder works on backend
        wait_until do
          procedure.reload.draft_revision.type_de_champ(children.first.stable_id).position == 1
        end
        # wait until turbo response
        expect(page).to have_text('Formulaire enregistré')

        # check reorder worked on backend
        reordered_children = children.reverse
        expect(procedure.reload.draft_revision.type_de_champs.filter(&:in_repetition?).map(&:stable_id)).to eq(reordered_children.map(&:stable_id))

        # check reorder rerendered champ component between target->destination
        reordered_children.each_with_index do |type_de_champ, position|
          expect(page).to have_selector("##{ActionView::RecordIdentifier.dom_id(type_de_champ, :type_de_champ_editor)} .type-de-champ-card__position", text: position + 1)
        end
      end

      scenario 'can configure limit repetitions on repetition champ' do
        repetition_tdc = initial_second_type_de_champ
        open_champ_properties('root_second_tdc', tab: 'Options')

        find("label[for='#{dom_id(repetition_tdc, :limit_repetitions)}']").click
        wait_until { repetition_tdc.reload.limit_repetitions == "1" }
        expect(page).to have_content('Formulaire enregistré')

        fill_in dom_id(repetition_tdc, :min_repetitions), with: '2'
        wait_until { repetition_tdc.reload.min_repetitions == "2" }

        fill_in dom_id(repetition_tdc, :max_repetitions), with: '5'
        wait_until { repetition_tdc.reload.max_repetitions == "5" }

        find("label[for='#{dom_id(repetition_tdc, :limit_repetitions)}']").click
        wait_until { repetition_tdc.reload.limit_repetitions == "0" }
        expect(repetition_tdc.reload.min_repetitions).to be_nil
        expect(repetition_tdc.reload.max_repetitions).to be_nil
      end
    end
  end

  context "unpublished changes navbar" do
    let(:procedure) { create(:procedure, :published) }

    before do
      login_as administrateur.user, scope: :user
      visit champs_admin_procedure_path(procedure)
    end

    scenario "navbar behavior for published and unpublished procedures" do
      expect(page).not_to have_selector('.sticky-header.sticky-header-warning')

      # Ajouter le premier champ
      find('.fr-btn.fr-btn--secondary.fr-btn--icon-left.fr-icon-add-line', match: :first).click
      open_champ_properties
      fill_in 'Libellé du champ', with: 'Premier champ'
      expect(page).to have_selector('.sticky-header.sticky-header-warning')
      expect(page).to have_content("Les modifications effectuées ne seront visibles qu’à la prochaine publication")
      close_champ_properties
      expect(page).to have_button('Publier les modifications')

      expect(page).to have_css('.type-de-champ-preview__libelle', text: 'Premier champ')

      # Ajouter le deuxième champ
      find('.fr-btn.fr-btn--secondary.fr-btn--icon-left.fr-icon-add-line', match: :first).click

      expect(page).to have_selector('.type-de-champ-card', count: 2, wait: 5)

      open_champ_properties(at: 2)
      fill_in 'Libellé du champ', with: 'Deuxième champ'
      select_type_de_champ('Choix simple')
      open_champ_properties_tab('Options')
      fill_in "Options de la liste", with: "" # make tdc invalid
      close_champ_properties

      expect(page).to have_css('.type-de-champ-preview__libelle', text: 'Premier champ')
      expect(page).to have_css('.type-de-champ-preview__libelle', text: 'Deuxième champ')

      expect(page).to have_selector('.sticky-header.sticky-header-warning')
      expect(page).to have_content("Les modifications effectuées ne seront visibles qu’à la prochaine publication")
      expect(page).to have_button('Publier les modifications', disabled: true)

      # Supprime dernier champ
      accept_alert do
        all('.fr-btn--tertiary-no-outline[title="Supprimer le champ"]').last.click
      end

      expect(page).to have_selector('.type-de-champ-card', count: 1, wait: 5)

      accept_alert do
        click_on "Publier les modifications"
      end

      expect(page).to have_content("démarche publiée")

      unpublished_procedure = create(:procedure)
      visit champs_admin_procedure_path(unpublished_procedure)

      find('.fr-btn.fr-btn--secondary.fr-btn--icon-left.fr-icon-add-line', match: :first).click
      open_champ_properties
      fill_in 'Libellé du champ', with: 'Nouveau champ'
      expect(page).to have_content('Formulaire enregistré')
      expect(page).not_to have_selector('.sticky-header.sticky-header-warning')
    end
  end

  context "SIRET field modal" do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :siret, libelle: "SIRET de test" }]) }

    scenario "loads modal content only when clicked" do
      visit champs_admin_procedure_path(procedure)

      expect(page).not_to have_content("Informations complémentaires au champ Numéro SIRET")
      within '.type-de-champ-card' do
        click_button "Liste des informations remontées"
      end

      within "#api-champ-columns-modal" do
        expect(page).to have_content("Informations complémentaires au champ Numéro SIRET")
        expect(page).to have_content("Entreprise raison sociale")
        expect(page).not_to have_content("SIRET de test – Commune") # no champ libelle

        click_button "Fermer"
      end

      expect(page).not_to have_selector("#api-champ-columns-modal[open]")
      within '.type-de-champ-card' do
        click_button "Liste des informations remontées"
      end
      expect(page).to have_content("Informations complémentaires au champ Numéro SIRET")
    end
  end

  context "Commune and Address field modals" do
    let(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :communes, libelle: "Commune de résidence" },
        { type: :address, libelle: "Adresse du domicile" },
      ])
    end

    scenario "loads modal content only when clicked" do
      visit champs_admin_procedure_path(procedure)

      # Test Commune field
      type_de_champ_elements = all('.type-de-champ-card')
      within type_de_champ_elements.first do
        expect(page).not_to have_content("Informations complémentaires au champ Commune")
        click_button "Liste des informations remontées"
      end

      within "#api-champ-columns-modal" do
        expect(page).to have_content("Informations complémentaires au champ Commune")
        expect(page).to have_content("Commune")
        expect(page).to have_content("Code INSEE")
        expect(page).to have_content("Département")

        click_button "Fermer"
      end

      expect(page).not_to have_selector("#api-champ-columns-modal[open]")

      # Test Address field
      within type_de_champ_elements.last do
        expect(page).not_to have_content("Informations complémentaires au champ Adresse")
        click_button "Liste des informations remontées"
      end

      within "#api-champ-columns-modal" do
        expect(page).to have_content("Informations complémentaires au champ Adresse")
        expect(page).to have_content("Adresse")
        expect(page).to have_content("Code INSEE")
        expect(page).to have_content("Département")

        click_button "Fermer"
      end

      expect(page).not_to have_selector("#api-champ-columns-modal[open]")
    end
  end
end
