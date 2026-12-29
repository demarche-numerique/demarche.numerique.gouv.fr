# frozen_string_literal: true

describe 'Instructing a dossier:', js: true do
  include ActiveJob::TestHelper
  include Logic
  include ZipHelpers

  let(:password) { SECURE_PASSWORD }
  let!(:instructeur) { create(:instructeur, password: password) }

  let!(:procedure) { create(:procedure, :published, instructeurs: [instructeur], instructeurs_can_edit_dossiers: true, private_type_de_champs: [{ type: 'checkbox', libelle: 'Yes/No', stable_id: 99 }, { libelle: 'Nom', mandatory: true, condition: ds_eq(champ_value(99), constant(true)) }]) }
  let!(:dossier) { create(:dossier, :en_construction, :with_entreprise, procedure: procedure) }

  scenario 'A instructeur can signin by email' do
    log_in(instructeur.email, password, check_email: true)
    expect(page).to have_current_path(instructeur_procedures_path)
  end

  context 'the instructeur is also a user' do
    scenario 'a instructeur can fill a dossier' do
      visit commencer_path(path: procedure.path)
      click_on 'J’ai déjà un compte'

      expect(page).to have_current_path new_user_session_path
      sign_in_with(instructeur.email, password, true)

      # connexion link erase user stored location
      # expect(page).to have_current_path(commencer_path(path: procedure.path))

      visit commencer_path(path: procedure.path)
      click_on 'Commencer un dossier'

      expect(page).to have_content('Identifier votre établissement')
      expect(page).to have_current_path(siret_dossier_path(procedure.reload.dossiers.last))
      expect(page).to have_content(procedure.libelle)
    end
  end

  scenario 'A instructeur can accept a dossier and add annotations' do
    login_as(instructeur.user, scope: :user)

    visit instructeur_procedures_path

    click_on(procedure.libelle, visible: true)
    expect(page).to have_current_path(instructeur_procedure_path(procedure))

    click_on dossier.user.email
    expect(page).to have_current_path(instructeur_dossier_path(procedure, dossier, statut: 'a-suivre'))

    # Verify annotations (inlined from "An instructeur can add annotations")
    click_on 'Annotations privées'
    expect(page).not_to have_field 'Nom', visible: true
    check 'Yes/No', allow_label_click: true
    expect(page).to have_field 'Nom'
    fill_in 'Nom', with: 'John Doe'
    expect(page).to have_text 'Annotations enregistrées'

    page.find('.back-btn').click

    click_on 'Suivre'
    click_on 'suivi'
    expect(page).to have_current_path(instructeur_procedure_path(procedure, statut: 'suivis'))

    click_on dossier.user.email
    expect(page).to have_current_path(instructeur_dossier_path(procedure, 'suivis', dossier))
    expect(page).to have_selector(".back-btn[href=\"#{instructeur_procedure_path(procedure, statut: 'suivis')}\"]")

    # Changing the state from the dossier page refreshes the regions reading the state
    # without reloading the page: a message being written, with its attachment (which the
    # persisted-form cache does not cover), survives it.
    within('.fr-tabs') { click_on 'Messagerie' }
    click_on 'Nouveau message'
    fill_in 'commentaire_body', with: 'Message en cours de rédaction'
    attach_file('Pièce jointe', Rails.root + 'spec/fixtures/files/piece_justificative_0.pdf')
    expect(page).to have_text('piece_justificative_0.pdf')

    click_on 'Passer en instruction'

    expect(page).to have_text('Dossier passé en instruction.')
    expect(page).to have_text('Rendre une décision')
    expect(page).to have_selector('.fr-badge', text: 'en instruction')
    expect(page).to have_field('commentaire_body', with: 'Message en cours de rédaction')
    expect(page).to have_text('piece_justificative_0.pdf')

    dossier.reload
    expect(dossier.state).to eq(Dossier.states.fetch(:en_instruction))

    # The "Modifier le dossier" button lives outside the header and is refreshed too.
    within('.fr-tabs') { click_on 'Demande' }
    expect(find_button('Modifier le dossier', disabled: true)[:title]).to eq('Vous ne pouvez pas modifier ce dossier car il est en instruction')

    find('.en-construction-menu button.dropdown-button').click
    within('#menu-en-construction') { click_on 'Repasser en construction' }

    expect(page).to have_text('Dossier repassé en construction.')
    expect(page).to have_selector('.fr-badge', text: 'en construction')
    expect(page).to have_link('Modifier le dossier')

    click_on 'Passer en instruction'

    expect(page).to have_selector('.fr-badge', text: 'en instruction')
    expect(page).to have_button('Modifier le dossier', disabled: true)

    # A mandatory annotation left empty: the autosave stream shows the alert
    # and hides the decision tiles in the instruction modal, the next save
    # puts them back
    click_on 'Annotations privées'
    fill_in 'Nom', with: ''
    expect(page).to have_text 'Annotations enregistrées'

    click_on 'Rendre une décision'
    within('#modal-instruction-button') do
      expect(page).to have_text('n’ont pas été correctement renseignées')
      expect(page).to have_css('#instruction-action-tiles.hidden', visible: :all)
    end
    within('#modal-instruction-button') { click_on 'Fermer' }
    # closing re-renders the modal content from the server; wait for it so the
    # next autosave stream lands on the fresh content
    expect(page).to have_css('#alert-error-annotation li', text: 'Nom', visible: :all)

    fill_in 'Nom', with: 'John Doe'
    click_on 'Rendre une décision'
    within('#modal-instruction-button') do
      expect(page).to have_link('Accepter le dossier')
      expect(page).to have_css('#alert-error-annotation.hidden', visible: :all)
    end
    within('#modal-instruction-button') { click_on 'Fermer' }

    visit instructeur_dossier_path(procedure, dossier, statut: 'suivis')
    click_on 'Rendre une décision'

    within('.instruction-button') do
      # FIXME click_on 'Accepter' is not working for some reason
      find_link('Accepter').click
    end

    within('.accept.motivation') do
      fill_in('motivation_accept', with: 'a good reason')
    end

    find('button', text: 'Valider la décision').click

    expect(page).to have_text('Le dossier a bien été traité. L’usager a été informé que son dossier a été accepté.')
    expect(page).to have_button('Déplacer dans “à archiver“')
    # The "Historique" block of the demande tab is refreshed too
    expect(page).to have_text('Accepté le')

    dossier.reload
    expect(dossier.state).to eq(Dossier.states.fetch(:accepte))
    expect(dossier.motivation).to eq('a good reason')
    # keep back up to date after most action on dossier
    expect(page).to have_selector(".back-btn[href=\"#{instructeur_procedure_path(procedure, statut: 'suivis')}\"]")

    click_on(procedure.libelle, visible: true)
    click_on 'traité'
    expect(page).to have_button('Repasser en instruction')
    click_on 'Mettre à la corbeille'
    expect(page).not_to have_button('Repasser en instruction')
  end

  scenario 'shows DSFR error when motivation is missing before refusing a dossier' do
    dossier.passer_en_instruction!(instructeur: instructeur)
    login_as(instructeur.user, scope: :user)

    visit instructeur_dossier_path(procedure, dossier)
    click_on 'Rendre une décision'

    within('.instruction-button') { find_link('Refuser').click }

    expect(page).to have_field('motivation_refuse')
    find('button', text: 'Valider la décision').click

    expect(page).to have_css('.fr-input-group--error')
    expect(page).to have_css('#motivation_refuse-error:not(.hidden)', text: '« Motivation » doit être rempli')
    expect(dossier.reload.state).to eq(Dossier.states.fetch(:en_instruction))

    fill_in('motivation_refuse', with: 'dossier irrecevable')
    expect(page).to have_no_css('.fr-input-group--error')

    find('button', text: 'Valider la décision').click

    expect(page).to have_text('Le dossier a bien été traité')
    expect(dossier.reload.state).to eq(Dossier.states.fetch(:refuse))
  end

  scenario 'moves focus to the justificatif file input when adding a justificatif' do
    dossier.passer_en_instruction!(instructeur: instructeur)
    login_as(instructeur.user, scope: :user)

    visit instructeur_dossier_path(procedure, dossier)
    click_on 'Rendre une décision'

    within('.instruction-button') { find_link('Refuser').click }
    expect(page).to have_field('motivation_refuse')

    within('.refuse.motivation') { click_on 'Ajouter un justificatif' }

    expect(page).to have_css('#dossier_justificatif_motivation_refuse:focus')
    expect(page).to have_no_css('#motivation_refuse:focus')
  end

  scenario 'A instructeur can follow/unfollow a dossier and request an export' do
    login_as(instructeur.user, scope: :user)
    visit instructeur_procedures_path

    click_on(procedure.libelle, visible: true)
    test_statut_bar(a_suivre: 1, tous_les_dossiers: 1)
    dossier_present?(dossier.id, 'en construction')

    click_on 'Suivre'
    expect(page).to have_current_path(instructeur_procedure_path(procedure))
    test_statut_bar(suivi: 1, tous_les_dossiers: 1)
    expect(page).to have_text('Aucun dossier')

    click_on 'suivis par moi'
    expect(page).to have_current_path(instructeur_procedure_path(procedure, statut: 'suivis'))
    dossier_present?(dossier.id, 'en construction')

    click_on 'Ne plus suivre'
    expect(page).to have_current_path(instructeur_procedure_path(procedure, statut: 'suivis'))
    test_statut_bar(a_suivre: 1, tous_les_dossiers: 1)
    expect(page).to have_text('Aucun dossier')

    # Export (navigate back to default view)
    click_on 'à suivre'

    click_on "Télécharger un dossier"
    within(:css, '#tabpanel-standard1-panel') do
      choose "Fichier csv", allow_label_click: true
      click_on "Demander l’export"
    end

    expect(page).to have_css('#export-banner .alert-info', text: 'Votre dernier export est en cours de création.')

    find("button", text: "Téléchargements").click
    click_on "Liste des exports"
    expect(page).to have_text("Export .csv d’un dossier « à suivre » demandé il y a moins d’une minute")
    expect(page).to have_text("En préparation")
    expect(page).to have_css('#export-banner .alert-info')

    assert_performed_jobs 1 do
      perform_enqueued_jobs(only: ExportJob)
    end

    with_turbo_poll do
      expect(page).to have_css('#export-banner .alert-success', text: 'Le dernier export au format csv est prêt.')
    end

    within('#export-banner') { click_on 'Masquer le message' }
    expect(page).to have_no_css('#export-banner .alert')

    page.refresh
    expect(page).to have_text('Télécharger l’export')
    expect(page).to have_no_css('#export-banner .alert')
  end

  scenario 'A instructeur can see personnes impliquees, request avis, and send dossier to instructeurs' do
    instructeur_2 = create(:instructeur)
    instructeur_3 = create(:instructeur)
    procedure.defaut_groupe_instructeur.instructeurs << [instructeur_2, instructeur_3]

    send_dossier = double()
    expect(InstructeurMailer).to receive(:send_dossier).and_return(send_dossier).twice
    expect(send_dossier).to receive(:deliver_later).twice

    login_as(instructeur.user, scope: :user)
    visit instructeur_procedures_path

    click_on(procedure.libelle, visible: true)
    click_on 'Suivre'
    click_on 'suivi'
    click_on dossier.user.email

    click_on 'Avis externes'
    expect(page).to have_current_path(avis_instructeur_dossier_path(procedure, dossier, statut: 'suivis'))
    within('.fr-sidemenu') { click_on 'Demander un avis' }
    expect(page).to have_current_path(avis_new_instructeur_dossier_path(procedure, dossier, statut: 'suivis'))

    expert_email = 'expert@tps.com'
    ask_confidential_avis(expert_email, 'a good introduction')

    ask_confidential_avis(instructeur_2.email, 'a good introduction')

    click_on 'Personnes impliquées'
    expect(page).to have_current_path(personnes_impliquees_instructeur_dossier_path(procedure, dossier, statut: 'suivis'))
    expect(page).to have_text(expert_email)
    expect(page).to have_text(instructeur_2.email)

    # Send dossier to instructeurs (inlined)
    select_autocomplete('Emails', instructeur_2.email)
    select_autocomplete('Emails', instructeur_3.email)

    click_on 'Envoyer'

    expect(page).to have_text("Dossier envoyé")
  end

  scenario 'A instructeur can ask for an Archive' do
    archivable_procedure = create(:procedure, :published, public_type_de_champs: [{ type: :piece_justificative }], instructeurs: [instructeur])
    create(:dossier, :accepte, procedure: archivable_procedure)

    login_as(instructeur.user, scope: :user)
    visit list_instructeur_archives_path(archivable_procedure)

    expect {
      page.first(".fr-table .fr-btn").click
      expect(page).to have_text("Votre demande a été prise en compte")
    }.to have_enqueued_job(ArchiveCreationJob).with(archivable_procedure, an_instance_of(Archive), instructeur)
    expect(Archive.first.month).not_to be_nil
  end

  context 'with dossiers having attached files' do
    let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :piece_justificative }], instructeurs: [instructeur]) }
    let(:dossier) { create(:dossier, :en_construction, procedure: procedure) }
    let(:champ) { dossier.public_root_champs.first }
    let(:path) { 'spec/fixtures/files/piece_justificative_0.pdf' }
    let(:commentaire) { create(:commentaire, instructeur: instructeur, dossier: dossier) }

    before do
      dossier.passer_en_instruction!(instructeur: instructeur)
      champ.piece_justificative_file
        .attach(io: File.open(path),
                filename: "piece_justificative_0.pdf",
                content_type: "application/pdf",
                metadata: { virus_scan_result: ActiveStorage::VirusScanner::SAFE })

      login_as(instructeur.user, scope: :user)
      visit instructeur_dossier_path(procedure, dossier)
    end

    scenario 'A instructeur can download an archive containing a single attachment' do
      find(:css, '[aria-controls=print-pj-menu]').click
      click_on 'Télécharger le dossier et toutes ses pièces jointes'

      DownloadHelpers.wait_for_download
      zip_path = DownloadHelpers.download
      expect(zip_path).to include "dossier-#{dossier.id}.zip"

      files = read_zip_entries(zip_path)
      expect(files.size).to be 2
      expect(files[0]).to include('export')
      expect(files[1]).to include('piece_justificative_0')

      content = read_zip_file_content(zip_path, files[1])
      expect(content.size).to eq(File.size(path))
    end

    scenario 'A instructeur can download an archive containing several identical attachments' do
      commentaire
        .piece_jointe
        .attach(io: File.open(path),
                filename: "piece_justificative_0.pdf",
                content_type: "application/pdf",
                metadata: { virus_scan_result: ActiveStorage::VirusScanner::SAFE })

      find(:css, '[aria-controls=print-pj-menu]').click
      click_on 'Télécharger le dossier et toutes ses pièces jointes'

      DownloadHelpers.wait_for_download
      zip_path = DownloadHelpers.download
      expect(zip_path).to include "dossier-#{dossier.id}.zip"

      files = read_zip_entries(zip_path)
      expect(files.size).to be 3
      expect(files[0]).to include('export')
      expect(files[1]).to include('piece_justificative_0')
      expect(files[2]).to include('piece_justificative_0')
      expect(files[1]).not_to eq files[2]
      expect(read_zip_file_content(zip_path, files[1]).size).to be File.size(path)
      expect(read_zip_file_content(zip_path, files[2]).size).to be File.size(path)
    end

    before { DownloadHelpers.clear_downloads }
    after { DownloadHelpers.clear_downloads }
  end

  context 'with a single text annotation' do
    let(:procedure) { create(:procedure, :published, instructeurs: [instructeur], private_type_de_champs: [{ type: :text, libelle: 'Note' }]) }

    scenario 'pressing enter in the annotation saves it without leaving the page' do
      login_as(instructeur.user, scope: :user)
      visit annotations_privees_instructeur_dossier_path(procedure, dossier)

      fill_in 'Note', with: 'test'
      find_field('Note').send_keys(:enter)

      expect(page).to have_text 'Annotations enregistrées'
      expect(page).to have_current_path(annotations_privees_instructeur_dossier_path(procedure, dossier))
    end
  end

  context 'An instructeur can add labels' do
    let(:procedure) { create(:procedure, :with_labels, :published, instructeurs: [instructeur]) }

    scenario 'An instructeur can add and remove labels to a dossier' do
      login_as(instructeur.user, scope: :user)

      visit instructeur_dossier_path(procedure, dossier)
      click_on 'Ajouter un label'

      check 'À relancer', allow_label_click: true
      expect(page).to have_css('.fr-tag', text: "À relancer", count: 2)
      expect(dossier.dossier_labels.count).to eq(1)

      expect(page).not_to have_text('Ajouter un label')
      find('span.dropdown button.dropdown-button').click

      expect(page).to have_checked_field('À relancer')
      check 'Complet', allow_label_click: true

      expect(page).to have_css('.fr-tag', text: "Complet", count: 2)
      expect(dossier.dossier_labels.count).to eq(2)

      find('span.dropdown button.dropdown-button').click
      uncheck 'À relancer', allow_label_click: true

      expect(page).to have_unchecked_field('À relancer')
      expect(page).to have_checked_field('Complet')
      expect(page).to have_css('.fr-tag', text: "À relancer", count: 1)
      expect(page).to have_css('.fr-tag', text: "Complet", count: 2)
      expect(dossier.dossier_labels.count).to eq(1)
    end

    scenario 'Screen readers can tell a menu button from a disclosure button' do
      login_as(instructeur.user, scope: :user)
      visit instructeur_dossier_path(procedure, dossier)

      label_button = find('button[aria-expanded="false"]:not([aria-haspopup])', text: 'Ajouter un label')
      label_button.send_keys(:down)
      expect(page).to have_selector('button[aria-expanded="false"]', text: 'Ajouter un label')
      label_button.click
      expect(page).to have_selector('button[aria-expanded="true"]:focus', text: 'Ajouter un label')

      find('button[aria-haspopup="menu"]', text: 'Imprimer').send_keys(:down)
      expect(page).to have_selector('button[aria-expanded="true"]', text: 'Imprimer')
      expect(page).to have_selector('[role="menuitem"]:focus', text: 'Tout le dossier')
    end

    scenario 'Keyboard users close the label disclosure by tabbing out of it or with Escape' do
      login_as(instructeur.user, scope: :user)
      visit instructeur_dossier_path(procedure, dossier)

      click_on 'Ajouter un label'
      find('.dropdown-label a', text: 'administrateurs de la démarche').send_keys(:tab)
      expect(page).to have_selector('button[aria-expanded="false"]', text: 'Ajouter un label')
      expect(page).not_to have_selector('button:focus', text: 'Ajouter un label')

      click_on 'Ajouter un label'
      find_field('À relancer', visible: :all).send_keys(:escape)
      expect(page).to have_selector('button[aria-expanded="false"]:focus', text: 'Ajouter un label')
    end
  end

  context 'An instructeur can see original dossier' do
    let(:public_type_de_champs) do
      [
        { type: 'header_section', libelle: 'Header Section', stable_id: 99 },
        { stable_id: 999, libelle: 'Nom' },
        { type: 'checkbox', stable_id: 9999, libelle: 'Checkbox' },
      ]
    end
    let(:procedure) { create(:procedure, :published, instructeurs: [instructeur], public_type_de_champs:) }
    let!(:dossier) { create(:dossier, :brouillon, :with_entreprise, :with_populated_champs, procedure:) }

    before do
      dossier.passer_en_construction!
      dossier.reload
      procedure.draft_revision.remove_type_de_champ(9999)
      procedure.draft_revision.add_type_de_champ(type_champ: :yes_no, libelle: 'Yes No')
      procedure.draft_revision.find_and_ensure_exclusive_use(99).update(libelle: 'Updated Header')
      procedure.publish_revision!(procedure.administrateurs.first)
      dossier.rebase!
    end

    scenario 'can see original dossier' do
      login_as(instructeur.user, scope: :user)

      visit instructeur_dossier_path(procedure, dossier)

      expect(page).to have_text("Updated Header")
      expect(page).to have_text("Nom")
      expect(page).not_to have_text("Checkbox")
      expect(page).to have_text("Yes No")

      expect(page).to have_text("Il ne s’agit pas de la version d’origine déposée par l’usager")
      click_on "Afficher la version d’origine"
      expect(page).to have_current_path(original_instructeur_dossier_path(procedure, dossier))

      expect(page).to have_text("Header Section")
      expect(page).to have_text("Nom")
      expect(page).to have_text("Checkbox")

      expect(page).to have_text("VERSION D’ORIGINE DÉPOSÉE PAR L’USAGER")

      click_on "Retour au dossier"
      expect(page).to have_current_path(instructeur_dossier_path(procedure, dossier))
    end
  end

  def log_in(email, password, check_email: false)
    visit new_user_session_path
    expect(page).to have_current_path(new_user_session_path)

    sign_in_with(email, password, check_email)

    expect(page).to have_current_path(instructeur_procedures_path)
  end

  def ask_confidential_avis(to, introduction)
    fill_in 'avis_emails', with: to
    fill_in 'avis_introduction', with: introduction
    choose 'confidentiel_true', allow_label_click: true
    within('form#new_avis') { click_on "Envoyer la demande d’avis" }
    click_on 'Demander un avis'
  end

  def test_statut_bar(a_suivre: 0, suivi: 0, traite: 0, tous_les_dossiers: 0, archive: 0)
    texts = [
      "#{a_suivre} à suivre",
      "#{suivi} suivis par moi",
      "#{traite} traités",
      "#{tous_les_dossiers} au total",
      "à archiver",
    ]

    texts.each { |text| expect(page).to have_text(text) }
  end

  def dossier_present?(id, statut)
    within(:css, '.dossiers-table') do
      expect(page).to have_text(id)
      expect(page).to have_text(statut)
    end
  end
end
