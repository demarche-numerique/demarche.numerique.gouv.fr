# frozen_string_literal: true

describe 'The user', js: true do
  let(:password) { SECURE_PASSWORD }
  let!(:user) { create(:user, password: password) }

  let(:procedure) { create(:procedure, :published, :for_individual, :with_all_champs_mandatory) }
  let(:user_dossier) { user.dossiers.first }

  scenario 'fill a dossier', vcr: true do
    log_in_fast(user, procedure)

    # wait for react components to be initialized
    find('.dom-ready')

    # fill data
    fill_in('text', with: 'super texte', match: :first)
    fill_in('textarea', with: 'super textarea')
    fill_in('date', with: '2012-12-12', match: :first)

    fill_in('datetime', with: '2023-01-06T07:05')
    fill_in('decimal_number', with: '17')
    fill_in('integer_number', with: '12')
    scroll_to(find_field('checkbox'), align: :center)
    find('label', text: 'checkbox').click
    find('label', text: 'Madame').click
    fill_in('email', with: 'loulou@yopmail.com')
    fill_in('phone', with: '0123456789')
    scroll_to(find_field('Non'), align: :center)
    find('label', text: 'Non').click
    find('.fr-radio-group label', text: 'val2').click
    find('.fr-checkbox-group label', text: 'val1').click
    find('.fr-checkbox-group label', text: 'val3').click
    select('bravo', from: form_id_for('simple_choice_drop_down_list_long'))

    select_autocomplete('multiple_choice_drop_down_list_long', 'alpha')
    wait_until { champ_value_for('multiple_choice_drop_down_list_long') == ['alpha'].to_json }

    select_autocomplete('multiple_choice_drop_down_list_long', 'charly')
    wait_until { champ_value_for('multiple_choice_drop_down_list_long') == ['alpha', 'charly'].to_json }

    select('Australie', from: form_id_for('pays'))
    select('Martinique', from: form_id_for('regions'))
    select('02 – Aisne', from: form_id_for('departements'))

    scroll_to(find_field('communes'), align: :center)
    fill_in('communes', with: '60400')
    find('.fr-menu__item', text: 'Brétigny (60400)').click
    wait_until { champ_value_for('communes') == "Brétigny" }

    # scroll_to(find_field('annuaire_education'), align: :center)
    # fill_in('annuaire_education', with: 'Moulin')
    # find('.fr-menu__item', text: 'Ecole primaire Jean Moulin, Moulins (0030323K)').click
    # wait_until { champ_for('annuaire_education').external_id == "0030323K" }

    fill_in('dossier_link', with: '123')
    within("##{champ_for('piece_justificative').input_group_id}") do
      find('input[type=file]').attach_file(Rails.root + 'spec/fixtures/files/file.pdf')
    end

    expect(page).to have_css('p.autosave-status', text: 'Enregistrement automatique du dossier', visible: true)
    wait_for_autosave

    # check data on the dossier
    expect(user_dossier.brouillon?).to be true
    expect(champ_value_for('text')).to eq('super texte')
    expect(champ_value_for('textarea')).to eq('super textarea')
    expect(champ_value_for('date')).to eq('2012-12-12')
    expect(champ_value_for('datetime')).to eq(Time.zone.parse('2023-01-06T07:05:00').iso8601)
    expect(champ_value_for('decimal_number')).to eq('17')
    expect(champ_value_for('integer_number')).to eq('12')
    expect(champ_value_for('checkbox')).to eq('true')
    expect(champ_value_for('civilite')).to eq('Mme')
    expect(champ_value_for('email')).to eq('loulou@yopmail.com')
    expect(champ_value_for('phone')).to eq('0123456789')
    expect(champ_value_for('yes_no')).to eq('false')
    expect(champ_value_for('simple_drop_down_list')).to eq('val2')
    expect(champ_value_for('simple_choice_drop_down_list_long')).to eq('bravo')
    expect(JSON.parse(champ_value_for('multiple_choice_drop_down_list_long'))).to match(['alpha', 'charly'])
    expect(JSON.parse(champ_value_for('multiple_drop_down_list'))).to match(['val1', 'val3'])
    expect(champ_value_for('pays')).to eq('Australie')
    expect(champ_value_for('regions')).to eq('Martinique')
    expect(champ_value_for('departements')).to eq('Aisne')
    expect(champ_value_for('communes')).to eq('Brétigny')
    expect(champ_value_for('dossier_link')).to eq('123')
    expect(champ_value_for('piece_justificative')).to be_nil # antivirus hasn't approved the file yet

    ## check data on the gui

    expect(page).to have_field('text', with: 'super texte')
    expect(page).to have_field('textarea', with: 'super textarea')
    expect(page).to have_field('date', with: '2012-12-12')
    expect(page).to have_field('datetime', with: '2023-01-06T07:05')
    expect(page).to have_checked_field('checkbox')
    expect(page).to have_checked_field('Madame')
    expect(page).to have_field('email', with: 'loulou@yopmail.com')
    expect(page).to have_field('phone', with: '0123456789')
    expect(page).to have_checked_field('Non')
    expect(page).to have_checked_field('val2')
    expect(page).to have_checked_field('val1')
    expect(page).to have_checked_field('val3')
    expect(page).to have_selected_value('simple_choice_drop_down_list_long', selected: 'bravo')
    expect(page).to have_selected_value('pays', selected: 'Australie')
    expect(page).to have_selected_value('regions', selected: 'Martinique')
    expect(page).to have_selected_value('departements', selected: '02 – Aisne')
    within("##{champ_for('multiple_choice_drop_down_list_long').input_group_id}") do
      expect(page).to have_text('alpha')
      expect(page).to have_text('charly')
    end
    expect(page).to have_field('communes', with: 'Brétigny (60400)')
    expect(page).to have_selected_value('pays', selected: 'Australie')
    expect(page).to have_field('dossier_link', with: '123')
    expect(page).to have_text('file.pdf')
  end

  scenario 'fill nothing and every error anchor links points to an existing element' do
    log_in_fast(user, procedure)
    click_on 'Déposer le dossier'

    expect(page).to have_selector("#sumup-errors")
    all('.error-anchor').map do |link_element|
      error_anchor = URI(link_element['href'])
      expect(page).to have_selector("##{error_anchor.fragment}")
    end
  end

  let(:procedure_with_repetition) do
    create(:procedure, :published, :for_individual, public_type_de_champs: [{ type: :repetition, mandatory: true, children: [{ libelle: 'sub type de champ' }] }])
  end

  scenario 'fill a dossier with repetition' do
    log_in_fast(user, procedure_with_repetition)

    fill_in('sub type de champ', with: 'super texte')
    expect(page).to have_field('sub type de champ', with: 'super texte')

    # first repetition have a destroy hidden
    expect(page).to have_selector(".repetition .champs-group .utils-repetition-required-destroy-button", count: 1, visible: false)
    expect(page).to have_selector(".repetition .champs-group", count: 1)

    # adding an element means we can ddestroy last item
    click_on 'Ajouter un élément à'
    expect(page).to have_selector(".repetition .champs-group:first-child .utils-repetition-required-destroy-button", count: 1, visible: false)
    expect(page).to have_selector(".repetition .champs-group", count: 2)
    expect(page).to have_selector(".repetition .champs-group:last-child .utils-repetition-required-destroy-button", count: 2, visible: true)
    # the add button is replaced by the stream, focus moves to the new row
    expect(page).to have_css('.repetition .repetition-row:last-child input:focus')

    within '.repetition .repetition-row:first-child' do
      fill_in('sub type de champ', with: 'un autre texte')
      blur
    end

    expect do
      within '.repetition .repetition-row:last-child' do
        accept_confirm do
          click_on 'Supprimer'
        end
      end
      wait_until { page.all(".repetition-row").size == 1 }
      # removing a repetition means one child only, thus its button destroy is not visible
      expect(page).to have_selector(".repetition .repetition-row:first-child .utils-repetition-required-destroy-button", count: 1, visible: false)
    end.to change { ChampData.where.not(discarded_at: nil).count }

    # the destroy button went away with its row, focus moves to the remaining row
    expect(page).to have_css('.repetition .repetition-row:first-child input:focus')
    # the announcement is appended after the focus, and must not steal it
    expect(page).to have_css('[role="status"]', text: '[2] sub type de champ supprimé', visible: :all)
    expect(page).to have_css('.repetition .repetition-row:first-child input:focus')
    expect(page).to have_field('sub type de champ', with: 'un autre texte')
  end

  let(:procedure_with_repetition_limited) do
    procedure = create(:procedure, :published, :for_individual, public_type_de_champs: [{ type: :repetition, libelle: 'bloc', children: [{ libelle: 'sous champ' }] }])
    tdc = procedure.draft_revision.public_root_type_de_champs.first
    tdc.update!(limit_repetitions: '1', max_repetitions: '2')
    procedure
  end

  scenario 'repetition with max limit disables add button when reached' do
    log_in_fast(user, procedure_with_repetition_limited)

    expect(page).to have_button('Ajouter un élément à « bloc »', disabled: false)
    dossier = user_dossier.reload

    click_on 'Ajouter un élément à « bloc »'
    expect(page).to have_selector('.repetition .champs-group', count: 2)

    expect(page).to have_button('Ajouter un élément à « bloc »', disabled: true)
  end

  let(:procedure_with_repetition_min) do
    procedure = create(:procedure, :published, :for_individual, public_type_de_champs: [{ type: :repetition, libelle: 'bloc', children: [{ libelle: 'sous champ', mandatory: true }] }])
    tdc = procedure.draft_revision.public_root_type_de_champs.first
    tdc.update!(limit_repetitions: '1', min_repetitions: '2')
    procedure
  end

  scenario 'repetition with min limit reports the error on submission and clears it once enough rows are filled' do
    log_in_fast(user, procedure_with_repetition_min)

    expect(page).to have_selector('.fr-alert.fr-alert--info.fr-alert--sm', text: 'Vous devez renseigner au minimum 2 élément(s).')
    expect(page).not_to have_content('doit contenir au minimum 2 élément(s)')

    within(all('.repetition-row').first) { fill_in 'sous champ', with: 'premier' }
    wait_for_autosave
    click_on 'Ajouter un élément à « bloc »'
    expect(page).to have_selector('.repetition-row', count: 2)
    expect(page).not_to have_selector('.editable-champ-repetition.fr-fieldset--error')

    click_on 'Déposer le dossier'

    expect(page).to have_content('« bloc » doit contenir au minimum 2 élément(s)')
    expect(page).to have_content('« [2] sous champ » doit être rempli')
    expect(page).to have_selector('.editable-champ-repetition.fr-fieldset--error')

    click_on 'Ajouter un élément à « bloc »'
    expect(page).to have_selector('.repetition-row', count: 3)
    expect(page).to have_selector('.editable-champ-repetition.fr-fieldset--error')

    within(all('.repetition-row').last) { fill_in 'sous champ', with: 'troisième' }
    wait_for_autosave

    expect(page).not_to have_content('« bloc » doit contenir au minimum 2 élément(s)')
    expect(page).not_to have_selector('.editable-champ-repetition.fr-fieldset--error')
    expect(page).to have_content('« [2] sous champ » doit être rempli')
  end

  def procedure_with_limited_repetition(libelle:, children:, min:)
    procedure = create(:procedure, :published, :for_individual, public_type_de_champs: [{ type: :repetition, mandatory: true, libelle:, children: }])
    procedure.draft_revision.public_root_type_de_champs.first.update!(limit_repetitions: '1', min_repetitions: min)
    procedure
  end

  scenario 'repetition with min limit clears the error once a piece justificative fills the missing row' do
    log_in_fast(user, procedure_with_limited_repetition(libelle: 'bloc pj', children: [{ type: :piece_justificative, libelle: 'justificatif' }], min: '2'))

    within(all('.repetition-row').first) { find_field('justificatif').attach_file(Rails.root + 'spec/fixtures/files/file.pdf') }
    expect(page).to have_text('file.pdf')
    click_on 'Ajouter un élément à « bloc pj »'
    expect(page).to have_selector('.repetition-row', count: 2)

    click_on 'Déposer le dossier'
    expect(page).to have_content('« bloc pj » doit contenir au minimum 2 élément(s)')
    expect(page).to have_selector('.editable-champ-repetition.fr-fieldset--error')

    within(all('.repetition-row').last) { find_field('justificatif').attach_file(Rails.root + 'spec/fixtures/files/RIB.pdf') }
    expect(page).to have_text('RIB.pdf')

    expect(page).not_to have_content('« bloc pj » doit contenir au minimum 2 élément(s)')
    expect(page).not_to have_selector('.editable-champ-repetition.fr-fieldset--error')
  end

  scenario 'repetition with min limit counts a row once its checkbox is checked' do
    log_in_fast(user, procedure_with_limited_repetition(libelle: 'bloc case', children: [{ type: :checkbox, libelle: 'case', mandatory: false }], min: '1'))

    click_on 'Déposer le dossier'
    expect(page).to have_content('« bloc case » doit contenir au minimum 1 élément(s)')

    within(all('.repetition-row').first) { find('label', text: 'case').click }
    wait_for_autosave

    expect(page).not_to have_content('« bloc case » doit contenir au minimum 1 élément(s)')
    expect(page).not_to have_selector('.editable-champ-repetition.fr-fieldset--error')
  end

  let(:procedure_with_repetition_2) do
    create(:procedure, :published, :for_individual, public_type_de_champs: [{ type: :text, mandatory: true, libelle: 'texte obligatoire' }, { type: :repetition, mandatory: true, libelle: 'repetition', children: [{ libelle: 'sub type de champ' }] }])
  end

  scenario 'do not fill a dossier with repetition and check errors on champs' do
    log_in_fast(user, procedure_with_repetition_2)
    click_on 'Déposer le dossier'

    # errors in header section
    expect(page).to have_content('texte obligatoire doit être rempli')
    expect(page).to have_content('repetition - [1] sub type de champ doit être rempli')

    # errors on champs
    expect(page).to have_content('« texte obligatoire » doit être rempli')
    expect(page).to have_content('« [1] sub type de champ » doit être rempli')
  end

  let(:simple_procedure) {
    create(:procedure, :published, :for_individual, public_type_de_champs: [
      { mandatory: true, libelle: 'texte obligatoire' }, { mandatory: false, libelle: 'texte optionnel' },
      { mandatory: false, libelle: "nombre entier", type: :integer_number },
      { mandatory: false, libelle: "nombre décimal", type: :decimal_number },
      { mandatory: false, libelle: 'address', type: :address },
      { mandatory: false, libelle: 'IBAN', type: :iban },
    ], duree_conservation_dossiers_dans_ds: 6)
  }

  scenario 'save an incomplete dossier as draft but cannot not submit it' do
    log_in_fast(user, simple_procedure)

    # Check an incomplete dossier can be saved as a draft, even when mandatory fields are missing
    fill_in('texte optionnel', with: 'ça ne suffira pas')
    wait_for_autosave

    expect(page).to have_current_path(brouillon_dossier_path(user_dossier))

    fill_in('IBAN', with: 'FR')
    wait_until { champ_value_for('IBAN') == 'FR' }

    expect(page).to have_content 'est invalide. Saisissez un numéro IBAN valide. Exemple (France) : FR76 1234 1234 1234 1234 1234 123'

    fill_in('IBAN', with: 'FR7630006000011234567890189')
    wait_until { champ_value_for('IBAN') == 'FR76 3000 6000 0112 3456 7890 189' }
    expect(page).not_to have_content 'est invalide. Saisissez un numéro IBAN valide. Exemple (France) : FR76 1234 1234 1234 1234 1234 123'

    # Check an incomplete dossier cannot be submitted when mandatory fields are missing
    click_on 'Déposer le dossier'
    expect(user_dossier.reload.brouillon?).to be(true)
    expect(page).to have_current_path(brouillon_dossier_path(user_dossier))

    # Check a dossier can be submitted when all mandatory fields are filled
    fill_in('texte obligatoire', with: 'super texte')
    wait_until { champ_value_for('texte obligatoire') == 'super texte' }

    click_on 'Déposer le dossier'
    wait_until { user_dossier.reload.en_construction? }
    expect(page).to have_current_path(merci_dossier_path(user_dossier))
  end

  scenario 'fill address in BAN and submit dossier', vcr: true do
    log_in_fast(user, simple_procedure)

    address_locator = "Saisissez une adresse, une voie, un lieu-dit ou une commune. Exemple : 11 rue Réaumur, Paris"
    scroll_to(find_field(address_locator), align: :center)
    fill_in(address_locator, with: '78 Rue du Grés 30310 Vergè')
    find('.fr-menu__item', text: '78 Rue du Grés 30310 Vergèze').click
    wait_until { champ_value_for('address') == '78 Rue du Grés 30310 Vergèze' }
    wait_until { champ_for('address').full_address? }
    expect(champ_for('address').departement_code_and_name).to eq('30 – Gard')

    fill_in('texte obligatoire', with: 'pour déposer')

    click_on 'Déposer le dossier'
    expect(page).to have_text("Merci")
  end

  scenario 'fill address not in BAN and submit dossier', vcr: true do
    log_in_fast(user, simple_procedure)

    find('label', text: 'Je ne trouve pas mon adresse dans les suggestions').click
    fill_in('Numéro et nom de voie, ou lieu-dit', with: '2 rue de la paix')
    scroll_to(find_field('Ville ou commune'), align: :center)
    fill_in('Ville ou commune', with: '60400')
    find('.fr-menu__item', text: 'Brétigny (60400)').click
    wait_until { champ_for('address').city_name == 'Brétigny' }
    expect(champ_for('address').street_address).to eq('2 rue de la paix')
    expect(champ_for('address').full_address?).to be_truthy

    # Becomes international
    select('Bolivie', from: form_id_for('Pays'))
    wait_until { champ_for('address').country_code == 'BO' }
    # wait for the form to become international
    expect(page).to have_content('12 Main Street')

    fill_in('Ville', with: 'La Paz')
    wait_until { champ_for('address').city_name == 'La Paz' }

    fill_in('Code postal', with: '123')
    wait_until { champ_for('address').postal_code == '123' }
    expect(champ_for('address').full_address?).to be_truthy

    # Becomes France again
    select('France', from: form_id_for('Pays'))
    wait_until { champ_for('address').country_code == 'FR' }
    fill_in('Ville ou commune', with: '60400')
    find('.fr-menu__item', text: 'Brétigny (60400)').click
    wait_until { champ_for('address').city_name == 'Brétigny' }

    fill_in('texte obligatoire', with: 'pour déposer')

    click_on 'Déposer le dossier'
    expect(page).to have_text("Merci")
  end

  scenario 'try submitting not complete not in BAN' do
    stub_request(:get, "https://data.geopf.fr/geocodage/search?limit=10&q=2%20rue%20de%20la%20paix,%2092094%20Belgique")
      .to_return(body: '{"type":"FeatureCollection","version":"draft","features":[]}')

    log_in_fast(user, simple_procedure)

    find('label', text: 'Je ne trouve pas mon adresse dans les suggestions').click
    fill_in('Numéro et nom de voie, ou lieu-dit', with: '2 rue de la paix')

    click_on 'Déposer le dossier'

    expect(page).to have_content("Renseigner la ville ou commune") # errors list on top
    expect(champ_for('address').street_address).to eq('2 rue de la paix')

    scroll_to(find_field('Ville ou commune'), align: :top)
    expect(page).to have_content("Renseigner la ville ou commune") # error below commune field
  end

  scenario 'numbers champs formatting' do
    log_in_fast(user, simple_procedure)

    fill_in('nombre entier', with: '300 environ')
    wait_until {
      champ_value_for('nombre entier') == '300'
    }

    fill_in('nombre entier', with: '-256')
    wait_until {
      champ_value_for('nombre entier') == '-256'
    }

    fill_in('nombre décimal', with: '123 456,78')
    wait_until {
      champ_value_for('nombre décimal') == '123456.78'
    }
    champ_past_value_for('nombre décimal', '123 456,78')
    wait_until {
      champ_value_for('nombre décimal') == '123456.78'
    }

    fill_in('nombre décimal', with: '123 456.78')
    wait_until {
      champ_value_for('nombre décimal') == '123456.78'
    }
    champ_past_value_for('nombre décimal', '123 456.78')
    wait_until {
      champ_value_for('nombre décimal') == '123456.78'
    }

    fill_in('nombre décimal', with: '123 456.002')
    wait_until {
      champ_value_for('nombre décimal') == '123456.002'
    }
    fill_in('nombre décimal', with: '123 456,002')
    wait_until {
      champ_value_for('nombre décimal') == '123456.002'
    }

    champ_past_value_for('nombre décimal', '1,234.56')
    wait_until {
      champ_value_for('nombre décimal') == '1234.56'
    }

    champ_past_value_for('nombre décimal', '-1,234.56')
    wait_until {
      champ_value_for('nombre décimal') == '-1234.56'
    }

    champ_past_value_for('nombre décimal', '1.234,56')
    wait_until {
      champ_value_for('nombre décimal') == '1234.56'
    }
  end

  scenario 'extends dossier experation date more than one time, ' do
    user_old_dossier = create(:dossier, :with_individual, procedure: simple_procedure, user: user, brouillon_close_to_expiration_notice_sent_at: 3.weeks.ago)
    login_as(user, scope: :user)
    visit brouillon_dossier_path(user_old_dossier)

    expect(page).to have_css('.fr-callout__title', text: 'Votre dossier a expiré', visible: true)
    find('#test-user-repousser-expiration').click
    expect(page).to have_no_selector('#test-user-repousser-expiration')

    months_before_expiration = Expired::MONTHS_BEFORE_BROUILLON_EXPIRATION + simple_procedure.duree_conservation_dossiers_dans_ds

    travel_to((months_before_expiration.months).from_now) do
      user_old_dossier.update(brouillon_close_to_expiration_notice_sent_at: 3.weeks.ago)
      # Months later: no session survives that, so the visitor signs in again.
      login_as(user, scope: :user)
      visit brouillon_dossier_path(user_old_dossier)
      expect(page).to have_css('.fr-callout__title', text: 'Votre dossier a expiré', visible: true)
      find('#test-user-repousser-expiration').click
      expect(page).to have_no_selector('#test-user-repousser-expiration')
    end
  end

  let(:procedure_with_pjs) { create(:procedure, :published, :for_individual, public_type_de_champs: [{ type: :piece_justificative, mandatory: true, libelle: 'Pièce justificative 1' }, { type: :piece_justificative, mandatory: true, libelle: 'Pièce justificative 2' }]) }

  scenario 'add an attachment' do
    log_in_fast(user, procedure_with_pjs)

    # Add attachments
    find_field('Pièce justificative 1').attach_file(Rails.root + 'spec/fixtures/files/file.pdf')
    find_field('Pièce justificative 2').attach_file(Rails.root + 'spec/fixtures/files/RIB.pdf')

    # Expect the files to be uploaded immediately
    expect(page).to have_text('file.pdf')
    expect(page).to have_text('RIB.pdf')
    expect(page).to have_button("Supprimer", title: "Supprimer le fichier RIB.pdf")

    # Expect the submit buttons to be enabled
    expect(page).to have_button('Déposer le dossier', disabled: false)

    # Reload the current page
    visit current_path

    # Expect the files to have been saved on the dossier
    expect(page).to have_text('file.pdf')
    expect(page).to have_text('RIB.pdf')
  end

  context 'with condition' do
    include Logic

    context 'with a repetition' do
      let(:stable_id) { 999 }
      let(:condition) { greater_than_eq(champ_value(stable_id), constant(18)) }
      let(:repetition_mandatory) { false }
      let(:procedure) do
        create(:procedure, :published, :for_individual,
          public_type_de_champs: [
            { type: :integer_number, libelle: 'UNIQ_LABEL', mandatory: false, stable_id: },
            {
              type: :repetition, libelle: 'repetition', mandatory: repetition_mandatory, condition:, children: [
                { type: :text, libelle: 'nom', mandatory: false },
                { type: :text, libelle: 'fromage', mandatory: false },
              ],
            },
          ])
      end

      scenario 'submit a dossier with an hidden mandatory champ within a repetition' do
        log_in_fast(user, procedure)
        fill_in('UNIQ_LABEL', with: 10)
        click_on 'Déposer le dossier'
        expect(page).to have_current_path(merci_dossier_path(user_dossier))
      end

      context 'condition for a mandatory repetition' do
        let(:repetition_mandatory) { true }

        scenario 'default rows is visible when condition is satisfied' do
          log_in_fast(user, procedure)

          fill_in('UNIQ_LABEL', with: 20)

          fill_in('nom', with: "got it")
          wait_for_autosave

          click_on 'Déposer le dossier'
          expect(page).to have_current_path(merci_dossier_path(user_dossier))
        end
      end

      scenario 'when there is a repetition there is a toggle button to expand all rows' do
        log_in_fast(user, procedure)
        fill_in('UNIQ_LABEL', with: 20)
        # add 4 rows
        click_on 'Ajouter'
        click_on 'Ajouter'
        click_on 'Ajouter'
        click_on 'Ajouter'
        # no toggle button because there is less than 5 rows
        expect(page).to have_selector('.repetition-toggle-all', text: 'Replier tous les éléments', visible: false)
        click_on 'Ajouter'
        # toggle button visible because there is 5 rows
        expect(page).to have_selector('.repetition-toggle-all', text: 'Replier tous les éléments', visible: true)

        # all rows are visible
        expect(page).to have_selector('.repetition-row label', text: 'fromage', visible: true, count: 5)

        scroll_to(find('.repetition-toggle-all'))
        click_on 'Replier tous les éléments'
        # toggle button changed to expand all
        expect(page).to have_selector('.repetition-toggle-all', text: 'Déplier tous les éléments', visible: true)
        # all rows are hidden
        expect(page).not_to have_selector('.repetition-row label', text: 'nom', visible: true)
      end
    end

    context 'with a header section' do
      let(:stable_id) { 999 }
      let(:procedure) do
        create(:procedure, :published, :for_individual,
          public_type_de_champs: [
            { type: :checkbox, libelle: 'avec_enfants', mandatory: false, stable_id: },
            { type: :header_section, libelle: 'Enfants', level: 1, condition: ds_eq(champ_value(stable_id), constant(true)) },
            { type: :text, libelle: 'prenom_enfant', mandatory: true },
            { type: :header_section, libelle: 'Divers', level: 1 },
            { type: :text, libelle: 'remarque', mandatory: false },
          ])
      end

      scenario 'the section shows and hides with its title, and asks nothing while hidden' do
        log_in_fast(user, procedure)

        expect(page).to have_css('label', text: 'remarque', visible: true)
        expect(page).to have_no_css('label', text: 'prenom_enfant', visible: true)
        expect(page).to have_css('.fr-fieldset__element[id$="-section"]', count: 1, visible: true)

        find('label', text: 'avec_enfants').click # check
        wait_for_autosave
        expect(page).to have_css('label', text: 'prenom_enfant', visible: true)
        expect(page).to have_css('.fr-fieldset__element[id$="-section"]', count: 2, visible: true)

        find('label', text: 'avec_enfants').click # uncheck
        wait_for_autosave
        expect(page).to have_no_css('label', text: 'prenom_enfant', visible: true)
        expect(page).to have_css('.fr-fieldset__element[id$="-section"]', count: 1, visible: true)

        click_on 'Déposer le dossier'
        expect(page).to have_current_path(merci_dossier_path(user_dossier))
      end

      context 'on a procedure where the condition of a header section hides its title only' do
        before { procedure.update!(section_conditions_enabled: false) }

        scenario 'the champs of the section stay' do
          log_in_fast(user, procedure)

          expect(page).to have_css('label', text: 'prenom_enfant', visible: true)
        end
      end
    end

    context 'with a header section standing in for the title of the next one' do
      let(:stable_id) { 999 }
      let(:procedure) do
        create(:procedure, :published, :for_individual,
          public_type_de_champs: [
            { type: :yes_no, libelle: 'association', mandatory: false, stable_id: },
            { type: :header_section, libelle: 'L’association déclare', level: 1, condition: ds_eq(champ_value(stable_id), constant(true)) },
            { type: :header_section, libelle: 'Le représentant légal déclare', level: 1, condition: ds_eq(champ_value(stable_id), constant(false)) },
            { type: :text, libelle: 'engagement', mandatory: false },
          ])
      end

      scenario 'the content of the section shows under either title' do
        log_in_fast(user, procedure)

        expect(page).to have_no_css('label', text: 'engagement', visible: true)

        page.find('label', text: 'Oui').click
        wait_for_autosave
        expect(page).to have_css('legend h3', text: 'L’association déclare', visible: true)
        expect(page).to have_css('label', text: 'engagement', visible: true)

        page.find('label', text: 'Non', exact_text: true).click
        wait_for_autosave
        expect(page).to have_css('legend h3', text: 'Le représentant légal déclare', visible: true)
        expect(page).to have_no_css('h3', text: 'L’association déclare', visible: true)
        expect(page).to have_css('label', text: 'engagement', visible: true)
        # both titles in the legend of the fieldset holding the champ
        expect(page).to have_css('fieldset:has(legend h3 + h3) label', text: 'engagement', visible: true)
      end
    end

    context 'with a condition inside repetition' do
      let(:a_stable_id) { 999 }
      let(:b_stable_id) { 9999 }
      let(:a_condition) { ds_eq(champ_value(a_stable_id), constant(true)) }
      let(:b_condition) { ds_eq(champ_value(b_stable_id), constant(true)) }
      let(:condition) { ds_or([a_condition, b_condition]) }
      let(:procedure) do
        create(:procedure, :published, :for_individual,
          public_type_de_champs: [
            { type: :checkbox, libelle: 'champ_a', mandatory: false, stable_id: a_stable_id },
            {
              type: :repetition, libelle: 'repetition', mandatory: true, children: [
                { type: :checkbox, libelle: 'champ_b', stable_id: b_stable_id },
                { type: :text, libelle: 'champ_c', condition: },
              ],
            },
          ])
      end

      scenario 'fill a dossier' do
        log_in_fast(user, procedure)

        expect(page).to have_no_css('label', text: 'champ_c', visible: true)
        find('label', text: 'champ_a').click # check
        wait_for_autosave

        expect(page).to have_css('label', text: 'champ_c', visible: true)
        find('label', text: 'champ_a').click # uncheck
        wait_for_autosave

        expect(page).to have_no_css('label', text: 'champ_c', visible: true)
        find('label', text: 'champ_b').click # check
        wait_for_autosave

        expect(page).to have_css('label', text: 'champ_c', visible: true)
      end
    end

    context 'with a required conditionnal champ' do
      let(:stable_id) { 999 }
      let(:condition) { greater_than_eq(champ_value(stable_id), constant(18)) }
      let(:procedure) do
        create(:procedure, :published, :for_individual,
          public_type_de_champs: [
            { type: :integer_number, libelle: 'UNIQ_LABEL', mandatory: false, stable_id: },
            { type: :text, libelle: 'nom', mandatory: true, condition: },
          ])
      end

      scenario 'submit a dossier with an hidden mandatory champ ' do
        log_in_fast(user, procedure)

        click_on 'Déposer le dossier'
        expect(page).to have_current_path(merci_dossier_path(user_dossier))
      end

      scenario 'cannot submit a reveal dossier with a revealed mandatory champ ' do
        log_in_fast(user, procedure)

        fill_in('UNIQ_LABEL', with: '18')
        expect(page).to have_css('label', text: 'nom', visible: :visible)
        expect(page).to have_css('.icon.mandatory')
        click_on 'Déposer le dossier'
        expect(page).to have_current_path(brouillon_dossier_path(user_dossier))
      end
    end

    context 'with a visibilite in cascade' do
      let(:age_stable_id) { 999 }
      let(:permis_stable_id) { 9999 }
      let(:tonnage_stable_id) { 99999 }
      let(:permis_condition) { greater_than_eq(champ_value(age_stable_id), constant(18)) }
      let(:tonnage_condition) { ds_eq(champ_value(permis_stable_id), constant(true)) }
      let(:parking_condition) { less_than_eq(champ_value(tonnage_stable_id), constant(20)) }

      let(:procedure) do
        create(:procedure, :published, :for_individual,
          public_type_de_champs: [
            { type: :integer_number, libelle: 'age du candidat', stable_id: age_stable_id, mandatory: false },
            { type: :yes_no, libelle: 'permis de conduire', stable_id: permis_stable_id, condition: permis_condition, mandatory: false },
            { type: :header_section, libelle: 'info voiture', condition: permis_condition, mandatory: false },
            { type: :integer_number, libelle: 'tonnage', stable_id: tonnage_stable_id, condition: tonnage_condition, mandatory: false },
            { type: :text, libelle: 'parking', condition: parking_condition, mandatory: false },
          ])
      end

      scenario 'fill a dossier' do
        log_in_fast(user, procedure)

        expect(page).to have_css('label', text: 'age du candidat', visible: true)
        expect(page).to have_no_css('legend', text: 'permis de conduire', visible: true)
        expect(page).to have_no_css('legend', text: 'info voiture', visible: true)
        expect(page).to have_no_css('label', text: 'tonnage', visible: true)

        fill_in('age du candidat', with: '18')
        expect(page).to have_css('legend', text: 'permis de conduire', visible: true)
        expect(page).to have_css('legend', text: 'info voiture', visible: true)
        expect(page).to have_no_css('label', text: 'tonnage', visible: true)

        page.find('label', text: 'Oui').click
        expect(page).to have_css('legend', text: 'permis de conduire', visible: true)
        expect(page).to have_css('label', text: 'tonnage', visible: true)

        fill_in('tonnage', with: '1')
        expect(page).to have_css('label', text: 'parking', visible: true)

        # try to fill with invalid data
        fill_in('tonnage', with: 'a')
        expect(page).to have_no_css('label', text: 'parking', visible: true)

        fill_in('age du candidat', with: '2')
        expect(page).to have_no_css('legend', text: 'permis de conduire', visible: true)
        expect(page).to have_no_css('label', text: 'tonnage', visible: true)

        fill_in('age du candidat', with: '18')
        wait_for_autosave

        # the champ keeps their previous value so they are all displayed
        expect(page).to have_css('legend', text: 'permis de conduire', visible: true)
        expect(page).to have_css('label', text: 'tonnage', visible: true)

        fill_in('age du candidat', with: '2')
        wait_for_autosave

        click_on 'Déposer le dossier'
        click_on 'Accéder au dossier'
        click_on 'Modifier le dossier'

        expect(page).to have_css('label', text: 'age du candidat', visible: true)
        expect(page).to have_no_css('legend', text: 'permis de conduire', visible: true)
        expect(page).to have_no_css('label', text: 'tonnage', visible: true)
      end
    end
  end

  context 'draft autosave' do
    scenario 'autosave a draft' do
      log_in_fast(user, simple_procedure)

      expect(page).to have_no_button('Enregistrer le brouillon')
      expect(page).to have_content('Enregistrement automatique du dossier')

      fill_in('texte obligatoire', with: 'a valid user input')
      wait_for_autosave
      wait_until { champ_value_for('texte obligatoire') == 'a valid user input' }

      visit current_path
      expect(page).to have_field('texte obligatoire', with: 'a valid user input')
    end

    scenario 'autosave shows reconnection link after being disconnected' do
      log_in_fast(user, simple_procedure)

      # When the user is disconnected
      # (either because signing-out in another tab, or because the session cookie expired)
      logout(:user)
      fill_in('texte obligatoire', with: 'a valid user input')

      # … an auth error message appears with a reconnection link (instead of a redirect)
      expect(page).to have_css('.autosave-status.failed', text: 'vous reconnecter')
      expect(page).to have_button('Déposer le dossier', disabled: true)
      click_link('vous reconnecter')

      # The link points to the current page; Devise intercepts and redirects to sign-in
      sign_in_with(user.email, password)
      expect(page).to have_current_path(brouillon_dossier_path(user_dossier))

      fill_in('texte obligatoire', with: 'a valid user input')
      wait_for_autosave
      expect(page).to have_button('Déposer le dossier', disabled: false)
    end
  end

  private

  def champ_value_for(libelle)
    champ_for(libelle).value
  end

  def champ_id_for(libelle)
    champ_for(libelle).focusable_input_id
  end

  def champ_past_value_for(libelle, value)
    execute_script("{
      let target = document.querySelector('##{champ_id_for(libelle)}');
      target.value = \"#{value}\";
      target.dispatchEvent(new CustomEvent('input', { bubbles: true }));
    }")
  end

  def champ_for(libelle)
    champs = user_dossier.reload.public_root_champs
    champ = champs.find { |c| c.libelle == libelle }
    champ.reload
  end

  def log_in_fast(user, procedure)
    create(:dossier, :with_individual, procedure: procedure, user: user)
    login_as user, scope: :user
    visit brouillon_dossier_path(user_dossier)
  end
end
