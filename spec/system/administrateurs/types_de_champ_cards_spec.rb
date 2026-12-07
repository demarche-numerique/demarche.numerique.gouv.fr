# frozen_string_literal: true

describe 'As an administrateur I can edit types de champ as cards', js: true do
  include ActionView::RecordIdentifier

  let(:administrateur) { procedure.administrateurs.first }
  let(:procedure) do
    create(:procedure, public_type_de_champs: [
      { type: :header_section, libelle: 'Informations préliminaires', children: [] },
      { type: :text, libelle: 'Intitulé du projet', description: 'Renseignez le nom de votre projet', mandatory: true },
      { type: :textarea, libelle: 'Description du projet' },
      { type: :drop_down_list, libelle: 'Ville', options: ['Paris', 'Lyon'] },
      { type: :repetition, libelle: 'Enfants', children: [{ type: :text, libelle: 'Prénom' }] },
    ])
  end
  let(:draft) { procedure.draft_revision }

  before do
    login_as administrateur.user, scope: :user
    visit champs_admin_procedure_path(procedure)
  end

  def libelles
    draft.reload.public_root_type_de_champs.map(&:libelle)
  end

  scenario 'each type de champ shows as a card previewing it' do
    expect(page).to have_css('.type-de-champ-card', count: 6)
    expect(page).to have_no_field('Libellé du champ')

    within champ_card('Intitulé du projet') do
      expect(page).to have_css('.type-de-champ-card__type', text: 'Texte court')
      expect(page).to have_css('.type-de-champ-preview__libelle', text: 'Intitulé du projet')
      expect(page).to have_content('Renseignez le nom de votre projet')
    end

    within champ_card('Informations préliminaires') do
      expect(page).to have_css('.type-de-champ-card__type', text: 'Titre de section (niveau 1)')
    end

    # a repetition holds the cards of its types de champ
    within champ_card('Enfants') do
      expect(page).to have_css('.type-de-champ-card', text: 'Prénom')
    end

    expect(page).to be_axe_clean.within('.types-de-champ-editor')
  end

  scenario 'the properties are edited in a drawer, and saved as they change' do
    open_champ_properties('Description du projet')

    within '#type-de-champ-drawer' do
      expect(page).to have_css('h2', text: 'Propriétés du champ « Texte long »')
      # ready to be renamed
      expect(page).to have_css('input[name="type_de_champ[libelle]"]:focus')
      fill_in 'Libellé du champ', with: 'Description détaillée'
      expect(page).to have_content('Formulaire enregistré')
      expect(page).to be_axe_clean.within('#type-de-champ-drawer')

      click_on 'Options'
      select 'Limité à 400 caractères'
    end

    # the card follows, and the drawer stays on the tab it was on
    expect(page).to have_css('.type-de-champ-preview__libelle', text: 'Description détaillée')
    expect(page).to have_css('.type-de-champ-card .fr-message--info', text: '400 caractères')
    expect(page).to have_css('#type-de-champ-drawer [role=tab][aria-selected=true]', text: 'Options')

    wait_until { draft.reload.public_root_type_de_champs.third.character_limit == '400' }
    # the keyboard still reaches the tab it is on, and only that one
    expect(page).to have_css('#type-de-champ-drawer [role=tab][tabindex="0"]', text: 'Options')
    expect(page).to have_css('#type-de-champ-drawer [role=tab][tabindex="-1"]', text: 'Général')
    expect(draft.public_root_type_de_champs.third.libelle).to eq('Description détaillée')

    # closing gives the focus back to what opened the drawer
    close_champ_properties
    expect(page.evaluate_script('document.activeElement.textContent')).to include('Propriétés')

    # a type without options has no tab for them: the arrow keys find no panel either
    open_champ_properties('Intitulé du projet')
    find('#type-de-champ-drawer [role=tab]', exact_text: 'Général').send_keys(:right)
    expect(page).to have_field('Libellé du champ', visible: true)
    expect(page).to have_css('#type-de-champ-drawer [role=tab][aria-selected=true]', text: 'Général')
  end

  context 'with a header section that depends on a type de champ' do
    include Logic

    let(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :yes_no, libelle: 'Avez-vous des enfants ?', stable_id: 1 },
        { type: :header_section, libelle: 'Enfants à charge', condition: ds_eq(champ_value(1), constant(true)) },
        { type: :text, libelle: 'Prénom de l’aîné' },
      ])
    end

    scenario 'what it holds says so, and leads to its condition' do
      open_champ_properties('Prénom de l’aîné', tab: 'Logique conditionnelle')

      within '#type-de-champ-drawer' do
        expect(page).to have_css('.type-de-champ-properties__inherited-conditions li', text: 'Titre de section Enfants à charge : (Avez-vous des enfants ? == Oui)')
        expect(page).to be_axe_clean.within('.type-de-champ-properties__inherited-conditions')

        click_on 'Enfants à charge'

        # the drawer stays open, on the condition of the header section
        expect(page).to have_css('h2', text: 'Titre de section')
        expect(page).to have_css('[role=tab][aria-selected=true]', text: 'Logique conditionnelle', visible: true)
        expect(page).to have_css('.condition-table', visible: true)
        expect(page).to have_no_css('.type-de-champ-properties__inherited-conditions')
      end

      expect(page).to have_current_path(champs_admin_procedure_path(procedure))

      # the focus goes back to the card that opened the drawer
      close_champ_properties
      expect(page.evaluate_script('document.activeElement.textContent')).to include('Prénom de l’aîné')
    end
  end

  scenario 'a link opens the page on the properties of a type de champ, on the tab it names' do
    ville = draft.public_root_type_de_champs.fourth
    visit champs_admin_procedure_path(procedure, properties: ville.stable_id, tab: 'options')

    expect(page).to have_css('#type-de-champ-drawer [role=tab][aria-selected=true]', text: 'Options', visible: true)
    expect(page).to have_field('Options de la liste', visible: true)
    # read once: loaded again, the page would open a drawer closed since
    expect(page).to have_current_path(champs_admin_procedure_path(procedure))

    # as if its card had opened it
    close_champ_properties
    expect(page.evaluate_script('document.activeElement.textContent')).to include('Ville')

    # without a tab, or with one it does not have, on the first one
    visit champs_admin_procedure_path(procedure, properties: ville.stable_id, tab: 'unknown')
    expect(page).to have_css('#type-de-champ-drawer [role=tab][aria-selected=true]', text: 'Général', visible: true)
    expect(page).to have_css('input[name="type_de_champ[libelle]"]:focus')

    # a type de champ the form does not hold opens nothing
    visit champs_admin_procedure_path(procedure, properties: 0)
    expect(page).to have_css('.type-de-champ-card', count: 6)
    expect(page).to have_current_path(champs_admin_procedure_path(procedure))
    expect(page).to have_no_css('#type-de-champ-drawer', visible: true)
  end

  scenario 'a type de champ changes type in the drawer' do
    open_champ_properties('Intitulé du projet')
    select_type_de_champ('Case à cocher seule')

    expect(page).to have_css('h2', text: 'Propriétés du champ « Case à cocher seule »')
    within champ_card('Intitulé du projet') do
      expect(page).to have_css('.type-de-champ-card__type', text: 'Case à cocher seule')
    end
    wait_until { draft.reload.public_root_type_de_champs.second.checkbox? }
  end

  scenario 'a card shows the moves it can make, as cards come and go around it' do
    children = '.type-de-champ-card__children .type-de-champ-item'
    # [up, down, after another], for each card of the repetition
    moves = -> do
      all("#{children} > .type-de-champ-card > .type-de-champ-card__footer").map do |footer|
        ['.move-up', '.move-down', 'select'].map { footer.find(it, visible: :all).visible? }
      end
    end

    within champ_card('Enfants') do
      expect(moves.call).to eq([[false, false, false]])

      all(:button, text: /Ajouter/, visible: true).last.click
      add_champ_menu_item('Texte court').click
      expect(page).to have_css(children, count: 2)
      # the second moves to the top of the repetition as well
      expect(moves.call).to eq([[false, true, true], [true, false, true]])

      all(:button, text: /Ajouter/, visible: true).last.click
      add_champ_menu_item('Texte court').click
      expect(page).to have_css(children, count: 3)
      expect(moves.call).to eq([[false, true, true], [true, true, true], [true, false, true]])
    end
  end

  # DSFR pins the body while the drawer is open, scrolled as the page was: the
  # menu of the types still gets the room to list them.
  scenario 'the type is picked in its menu from the bottom of the form' do
    page.execute_script('window.scrollTo(0, document.body.scrollHeight)')
    expect(page.evaluate_script('window.scrollY')).to be > 0

    open_champ_properties('Ville')
    find_by_id(find('label', exact_text: 'Type de champ')['for']).click
    find('.select-popover [role=option]', exact_text: 'Texte long').click

    expect(page).to have_css('h2', text: 'Propriétés du champ « Texte long »')
    wait_until { draft.reload.public_root_type_de_champs.fourth.textarea? }
  end

  scenario 'a condition shows as a badge on the card' do
    open_champ_properties('Enfants')

    within '#type-de-champ-drawer' do
      click_on 'Logique conditionnelle'
      click_on 'cliquer pour activer'
      expect(page).to have_css('.condition-table')
    end

    close_champ_properties
    within champ_card('Enfants') do
      expect(page).to have_css('.fr-badge', text: 'Logique conditionnelle')
    end
  end

  scenario 'a type de champ is added after another, with its properties left closed' do
    within(champ_card('Intitulé du projet').ancestor('li', match: :first)) { add_champ }

    expect(page).to have_css('.type-de-champ-card', count: 7)
    expect(page).to have_no_css('#type-de-champ-drawer', visible: true)
    wait_until { libelles.size == 6 }
    expect(libelles.third).to eq('Texte court')
  end

  scenario 'the button opens the menu of the types, with a search: the one picked is added, with the keyboard as well' do
    item = champ_card('Intitulé du projet').ancestor('li', match: :first)
    button = item.find_button("Ajouter\u00a0un\u00a0champ")
    expect(page).to have_css('[data-dropdown-menu-ready]', visible: :all)

    button.click
    # its types by category, the search focused
    expect(page).to have_css('[role=menu] [role=group] [role=menuitem]', exact_text: 'Texte long', visible: true)
    expect(page).to have_css('[role=menu] header', exact_text: 'Champs standards')
    expect(page).to have_css('input[type=search][aria-label="Rechercher un type de champ"]:focus')
    expect(button['aria-expanded']).to eq('true')
    # the arrows of the search scroll the menu, which axe does not see
    expect(page).to be_axe_clean.within('.dropdown-menu-popover').skipping('scrollable-region-focusable')

    find('input[type=search]').send_keys('piece')
    expect(page).to have_css('[role=menuitem]', count: 1, visible: true)
    add_champ_menu_item('Pièce à joindre').click

    expect(page).to have_css('.type-de-champ-card', count: 7)
    wait_until { draft.reload.public_root_type_de_champs.third.piece_justificative? }
    expect(libelles.third).to eq('Pièce à joindre')
    # the menu closes, the new card takes the focus
    expect(page).to have_no_css('[role=menuitem]')
    expect(page).to have_css("##{dom_id(draft.public_root_type_de_champs.third, :card_footer)} button[aria-controls='type-de-champ-drawer']:focus")

    # from the button with an arrow, and out of it
    button.send_keys(:down)
    expect(page).to have_css('input[type=search]:focus')
    find('input[type=search]').send_keys(:escape)
    expect(page).to have_no_css('[role=menuitem]')
    expect(button['aria-expanded']).to eq('false')
    expect(page.evaluate_script('document.activeElement === arguments[0]', button)).to be(true)

    button.send_keys(:down)
    find('input[type=search]').send_keys('expli', :down, :enter)
    wait_until { draft.reload.public_root_type_de_champs.third.explication? }
    expect(page).to have_css('.type-de-champ-card', count: 8)

    # what a repetition holds: no repetition
    find("##{dom_id(draft.type_de_champs.find { it.libelle == 'Prénom' }, :type_de_champ_editor)}").click_on "Ajouter\u00a0un\u00a0champ"
    expect(page).to have_css('[role=menuitem]', exact_text: 'Texte court', visible: true)
    expect(page).to have_no_css('[role=menuitem]', exact_text: 'Bloc répétable')
  end

  scenario 'a repetition folds what it holds, and counts it' do
    prenom = draft.public_root_type_de_champs.last.children.first
    within("##{dom_id(prenom, :type_de_champ_editor)}") { add_champ }
    expect(page).to have_css('.type-de-champ-card', count: 7)

    # a menu without a choice: the summary of the errors links to its card
    open_champ_properties('Prénom')
    select_type_de_champ('Choix simple')
    open_champ_properties_tab('Options')
    fill_in 'Options de la liste', with: ''
    expect(page).to have_css('#errors-summary a.error-anchor', text: 'Prénom')
    close_champ_properties

    fold = find_button("Contenu du bloc «\u00a0Enfants\u00a0»")
    expect(page).to have_no_css('.type-de-champ-card__count', visible: true)

    fold.click
    expect(fold['aria-expanded']).to eq('false')
    expect(page).to have_css('.type-de-champ-card__count', text: '2 champs', visible: true)
    expect(page).to have_no_css('.type-de-champ-card__children .type-de-champ-card', visible: true)
    expect(page).to be_axe_clean.within('.type-de-champ-card__children')

    # its card is rendered again, as folded as it was
    open_champ_properties('Enfants')
    within('#type-de-champ-drawer') { fill_in 'Libellé du champ', with: 'Enfants à charge' }
    expect(page).to have_css('.type-de-champ-preview__libelle', text: 'Enfants à charge')
    close_champ_properties
    expect(page).to have_css('.type-de-champ-card__count', text: '2 champs', visible: true)

    # a link to what it holds unfolds it
    find('#errors-summary a.error-anchor').click
    expect(page).to have_css('.type-de-champ-card__children .type-de-champ-card', count: 2, visible: true)
    expect(page).to have_no_css('.type-de-champ-card__count', visible: true)
    expect(find_button("Contenu du bloc «\u00a0Enfants à charge\u00a0»")['aria-expanded']).to eq('true')
  end

  context 'with a file attached to a type de champ' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :explication, libelle: 'Avant de commencer' }]) }

    scenario 'the card names the file while it is there' do
      open_champ_properties('Avant de commencer', tab: 'Options')
      find('.attachment-field input[type=file]').attach_file(Rails.root.join('spec/fixtures/files/file.pdf'))
      expect(page).to have_css('.type-de-champ-card .fr-message--info', text: 'Notice explicative : file.pdf')

      click_on 'Supprimer le fichier file.pdf'
      expect(page).to have_no_button('Supprimer le fichier file.pdf')
      expect(page).to have_no_css('.type-de-champ-card .fr-message--info', text: 'file.pdf')
    end
  end

  scenario 'what stands against a type de champ shows in its card' do
    open_champ_properties('Ville')
    within('#type-de-champ-drawer') { fill_in 'Libellé du champ', with: '' }

    stable_id = draft.public_root_type_de_champs.fourth.stable_id
    expect(page).to have_css("#editor_errors_type_de_champ_#{stable_id} .fr-message--error", text: 'doit être rempli')

    within('#type-de-champ-drawer') { fill_in 'Libellé du champ', with: 'Commune' }
    expect(page).to have_no_css('.type-de-champ-card__errors .fr-message--error')
  end

  scenario 'cards move and go' do
    within champ_card('Intitulé du projet') do
      click_on 'Déplacer le champ vers le bas'
    end
    wait_until { libelles.third == 'Intitulé du projet' }
    expect(page).to have_css('.types-de-champ-editor > ul > li:nth-child(3)', text: 'Intitulé du projet')

    within champ_card('Description du projet') do
      accept_alert { click_on 'Supprimer' }
    end
    expect(page).to have_css('.type-de-champ-card', count: 5)
    wait_until { libelles.exclude?('Description du projet') }
  end

  context 'with header sections holding types de champ' do
    let(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :text, libelle: 'Nom' },
        {
          type: :header_section, libelle: 'Identité', children: [
            { type: :text, libelle: 'Prénom' },
            { type: :header_section, libelle: 'Naissance', children: [{ type: :date, libelle: 'Date' }] },
          ],
        },
        { type: :header_section, libelle: 'Divers', children: [] },
        { type: :text, libelle: 'Remarques' },
      ])
    end

    # the form as the draft lays it out: what holds types de champ as { libelle => [...] }
    def layout(type_de_champs = draft.reload.public_type_de_champs)
      type_de_champs.map { it.header_section? ? { it.libelle => layout(it.children) } : it.libelle }
    end

    def type_de_champ(libelle) = draft.reload.type_de_champs.find { it.libelle == libelle }
    def move_select(libelle) = find("##{dom_id(type_de_champ(libelle), :move_to_place)}")
    def move(libelle, to:) = move_select(libelle).tap(&:click).select(to)

    # the places its select lists, once it took them from the ones of the
    # form: its own line keeps the label of the select at rest
    def places(libelle)
      select = move_select(libelle)
      select.click
      expect(select).to have_css('option[disabled]')
      select.all('option').map(&:text)
    end

    scenario 'a header section lists its types de champ after its card, numbered along the form' do
      identite, naissance, divers = ['Identité', 'Naissance', 'Divers'].map { type_de_champ(it) }

      expect(page).to have_css(".type-de-champ-card + .type-de-champ-item__children > ##{dom_id(identite, :children)} > ul > li", count: 2)
      expect(page).to have_css(".type-de-champ-card + .type-de-champ-item__children > ##{dom_id(naissance, :children)} > ul > li", count: 1)
      expect(page).to have_css('.type-de-champ-card__type', text: 'Titre de section (niveau 2)')
      expect(all('.type-de-champ-card__footer').map { it.find('.type-de-champ-card__position').text(normalize_ws: true)[/\d+/] })
        .to eq(['1', '2', '3', '4', '5', '6', '7'])

      # an empty one takes its first type de champ from its own button
      within("##{dom_id(divers, :type_de_champ_add_button)}") { add_champ }
      expect(page).to have_css("##{dom_id(divers, :children)} > ul > li", count: 1)
      expect(page).to have_css("##{dom_id(divers, :type_de_champ_add_button)}", visible: :hidden)
      wait_until { layout.third == { 'Divers' => ['Texte court'] } }
      expect(page).to have_css("##{dom_id(type_de_champ('Remarques'), :card_footer)} .type-de-champ-card__position", text: '8')

      # folded, it counts all it holds
      fold = find_button("Contenu de la section «\u00a0Identité\u00a0»")
      fold.click
      expect(fold['aria-expanded']).to eq('false')
      expect(page).to have_css("##{dom_id(identite, :children_count)}", text: '3 champs', visible: true)
      expect(page).to have_no_css("##{dom_id(identite, :children)} .type-de-champ-card", visible: true)
      expect(page).to be_axe_clean.within('.types-de-champ-editor')
    end

    scenario 'arrows move a type de champ within what holds it, a header section with what it holds' do
      prenom, identite = type_de_champ('Prénom'), type_de_champ('Identité')

      within(champ_card('Prénom')) { click_on 'Déplacer le champ vers le bas' }
      wait_until { layout.second == { 'Identité' => [{ 'Naissance' => ['Date'] }, 'Prénom'] } }
      # last of the header section: the only way is back
      expect(page).to have_css("##{dom_id(prenom, :move_up)}:focus")
      expect(page).to have_css("##{dom_id(prenom, :move_down)}", visible: :hidden)

      find("##{dom_id(identite, :move_up)}").click
      wait_until { layout == [{ 'Identité' => [{ 'Naissance' => ['Date'] }, 'Prénom'] }, 'Nom', { 'Divers' => [] }, 'Remarques'] }
      expect(page).to have_css('.types-de-champ-editor > ul > li:first-child', text: 'Naissance')
      expect(page).to have_css("##{dom_id(identite, :move_down)}:focus")
      expect(page).to have_css("##{dom_id(type_de_champ('Nom'), :card_footer)} .type-de-champ-card__position", text: '5')
    end

    scenario 'a type de champ moves after one of its kind or to the top of a header section, where the levels allow' do
      expect(places('Nom')).to eq(['Déplacer le champ', 'Au début de « 1. Identité » (2)', 'Après « Prénom » (3)', 'Au début de « 1.1. Naissance » (4)', 'Après « Date » (5)', 'Au début de « 2. Divers » (6)', 'Après « Remarques » (7)'])
      expect(places('Naissance')).to eq(['Au début', 'Après « 1. Identité » (2)', 'Au début de « 1. Identité » (2)', 'Déplacer la section', 'Après « 2. Divers » (6)', 'Au début de « 2. Divers » (6)'])
      # with the header section it holds, it fits nowhere below the first level but in an empty one
      expect(places('Identité')).to eq(['Au début', 'Déplacer la section', 'Après « 2. Divers » (6)', 'Au début de « 2. Divers » (6)'])

      move('Identité', to: "Au début de «\u00a02. Divers\u00a0» (6)")
      wait_until { layout == ['Nom', { 'Divers' => [{ 'Identité' => ['Prénom', { 'Naissance' => ['Date'] }] }] }, 'Remarques'] }
      expect(page).to have_css("##{dom_id(type_de_champ('Naissance'), :editor_error)} .type-de-champ-card__type", text: 'Titre de section (niveau 3)')
      expect(page).to have_css("##{dom_id(type_de_champ('Divers'), :children)} ##{dom_id(type_de_champ('Date'), :type_de_champ_editor)}")
      expect(places('Divers')).to eq(['Au début', 'Déplacer la section'])

      move('Date', to: "Après «\u00a0Nom\u00a0» (1)")
      wait_until { layout.first(2) == ['Nom', 'Date'] }
      expect(page).to have_css('.types-de-champ-editor > ul > li:nth-child(2)', text: 'Date')
      expect(page).to have_css("##{dom_id(type_de_champ('Date'), :move_to_place)}:focus")

      # no header section under the third level
      find("##{dom_id(type_de_champ('Naissance'), :type_de_champ_add_button)}").click_on "Ajouter\u00a0un\u00a0champ"
      expect(page).to have_css('[role=menuitem][aria-disabled=true]', exact_text: 'Titre de section', visible: true)
      add_champ_menu_item('Texte court').click
      wait_until { type_de_champ('Naissance').children.one? }
      open_champ_properties('Texte court')
      find_by_id(dom_id(type_de_champ('Texte court'), :type_champ)).click
      expect(page.document).to have_css('.select-popover [role=option][aria-disabled=true]', text: 'Titre de section')
    end

    scenario 'a type de champ becomes an empty header section, and one that is no more leaves what it held where it was' do
      open_champ_properties('Prénom')
      select_type_de_champ('Titre de section')
      wait_until { layout.second == { 'Identité' => [{ 'Prénom' => [] }, { 'Naissance' => ['Date'] }] } }
      expect(page).to have_css("##{dom_id(type_de_champ('Prénom'), :type_de_champ_add_button)}", visible: true)

      open_champ_properties('Identité')
      select_type_de_champ('Texte court')
      wait_until { layout == ['Nom', 'Identité', { 'Prénom' => [] }, { 'Naissance' => ['Date'] }, { 'Divers' => [] }, 'Remarques'] }
      close_champ_properties
      expect(page).to have_css('.types-de-champ-editor > ul > li', count: 6)
      expect(page).to have_css("##{dom_id(type_de_champ('Naissance'), :editor_error)} .type-de-champ-card__type", text: 'Titre de section (niveau 1)')
      expect(page).to have_no_css("##{dom_id(type_de_champ('Identité'), :children)}")

      # removed, a header section leaves what it holds as well
      within(champ_card('Naissance')) { accept_alert { find("##{dom_id(type_de_champ('Naissance'), :card_footer)}").click_on('Supprimer') } }
      wait_until { layout == ['Nom', 'Identité', { 'Prénom' => [] }, 'Date', { 'Divers' => [] }, 'Remarques'] }
      expect(page).to have_css('.types-de-champ-editor > ul > li:nth-child(4)', text: 'Date')
    end
  end

  context 'with a type de champ the routing reads' do
    before do
      allow_any_instance_of(Procedure).to receive(:stable_ids_used_by_routing_rules).and_return([draft.public_root_type_de_champs.fourth.stable_id])
      visit champs_admin_procedure_path(procedure)
    end

    scenario 'the card says so, and its type stays' do
      within champ_card('Ville') do
        expect(page).to have_css('.fr-badge', text: 'Routage')
        expect(page).to have_css('.fr-message--warning', text: 'Utilisé pour le routage')
        expect(page).to have_no_button('Supprimer')
      end
    end
  end

  context 'with annotations' do
    let(:procedure) { create(:procedure, private_type_de_champs: [{ type: :text, libelle: 'Avis du service' }]) }

    scenario 'the annotations show as cards too' do
      visit annotations_admin_procedure_path(procedure)

      open_champ_properties('Avis du service')
      within '#type-de-champ-drawer' do
        fill_in 'Libellé du champ', with: 'Avis du chef de service'
      end

      expect(page).to have_css('.type-de-champ-preview__libelle', text: 'Avis du chef de service')
    end
  end
end
