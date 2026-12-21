# frozen_string_literal: true

describe 'user dossiers list', js: true do
  let(:user) { create(:user) }

  before { login_as user, scope: :user }

  describe 'dossiers list' do
    before { create_list(:dossier, 11, :en_construction, user: user) }

    it 'shows search and filter UI' do
      visit dossiers_path
      expect(page).to have_selector('input[name=search]')
      expect(page).to have_button(text: /Filtrer les dossiers/i)
    end
  end

  describe 'card badges' do
    it 'shows the expiration badge on a brouillon close to expiration' do
      create(:dossier, user: user).tap { it.update_column(:expired_at, 5.days.from_now) }
      visit dossiers_path

      expect(page).to have_text('Expire dans 5 j.')
    end

    it 'shows the "Partagé avec moi" badge on an invited dossier' do
      shared_dossier = create(:dossier, :en_construction, user: create(:user))
      create(:invite, dossier: shared_dossier, user: user)
      visit dossiers_path

      expect(page).to have_css('.fr-badge--blue-cumulus', text: 'Partagé avec moi')
    end
  end

  describe 'pagination count' do
    before { create_list(:dossier, 30, :en_construction, user: user) }

    it 'shows the current range, not always starting at 1, on page 2' do
      visit dossiers_path(page: 2)

      expect(page).to have_css('h2.fr-h6', text: '26 - 30 sur 30 dossiers')
    end
  end

  describe 'search result page' do
    let(:user) { users.usager }

    before { create(:dossier, :en_construction, user:) }

    def expect_search_title(terms)
      expect(page).to have_title("Résultat de la recherche pour « #{terms} » · #{APPLICATION_NAME}")
    end

    it 'shows the result title and back link without moving focus on a direct visit' do
      visit dossiers_path(search: dossiers.en_construction.id.to_s)

      expect(page).to have_content('Résultat de la recherche pour')
      expect_search_title(dossiers.en_construction.id)
      expect(page).to have_link('Mes dossiers', href: dossiers_path)
      expect(page).to have_no_css('h2:focus')
    end

    it 'focuses the result count after each keyboard search' do
      visit dossiers_path

      [dossiers.en_construction, dossiers.accepte].each do |dossier|
        find('#search').set(dossier.id.to_s).send_keys(:enter)

        expect(page).to have_css('h2[tabindex="-1"]:focus', exact_text: '1 dossier')
        expect(page).to have_css("#dossier_#{dossier.id}")
        expect_search_title(dossier.id)
      end

      find('#search').set('').send_keys(:enter)
      expect(page).to have_title("Mes dossiers · #{APPLICATION_NAME}")
    end

    it 'restores the search title when navigating back and forward' do
      visit dossiers_path(search: dossiers.en_construction.id)
      find('#search').set('introuvable').send_keys(:enter)
      expect_search_title('introuvable')
      expect(page).to have_css('html:not([aria-busy]) #dossiers_list[complete]')

      page.go_back
      expect(page).to have_css("#dossier_#{dossiers.en_construction.id}")
      expect_search_title(dossiers.en_construction.id)

      page.go_forward
      expect(page).to have_css('h2', text: 'Aucun dossier ne correspond à votre recherche')
      expect_search_title('introuvable')
    end

    it 'focuses the empty state when a filter excludes the search result' do
      visit dossiers_path(state: ['accepte'])
      find('#search').set(dossiers.en_construction.id.to_s).send_keys(:enter)

      expect(page).to have_css('h2:focus', exact_text: 'Aucun dossier')
    end

    it 'focuses the empty state and then the count when retrying a mobile search' do
      Capybara.page.current_window.resize_to(375, 812)
      visit dossiers_path

      expect(page).not_to have_selector('.user-search-bar__form input[name=search]', visible: true)

      find('.user-search-bar__search-trigger').click

      within('#dossiers-search-modal') do
        fill_in 'search-mobile', with: 'introuvable'
        click_button('Rechercher')
      end

      expect(page).to have_css('h2:focus', text: 'Aucun dossier ne correspond à votre recherche')
      expect_search_title('introuvable')
      find('#search-no-result').set(dossiers.en_construction.id.to_s).send_keys(:enter)

      expect(page).to have_content('Résultat de la recherche pour')
      expect(page).to have_link('Mes dossiers', href: dossiers_path)
      expect(page).to have_css('h2:focus', text: '1 dossier')
      expect_search_title(dossiers.en_construction.id)
    end
  end

  describe 'corbeille link' do
    it 'is hidden when no hidden dossiers' do
      create_list(:dossier, 2, :en_construction, user: user)
      visit dossiers_path

      expect(page).not_to have_css('.mes-dossiers-header__corbeille')
    end

    it 'is visible with count when hidden dossiers exist' do
      create(:dossier, :en_construction, :hidden_by_user, user: user)
      create(:dossier, :en_construction, user: user)
      visit dossiers_path

      expect(page).to have_css('.mes-dossiers-header__corbeille')
      expect(page).to have_text('Corbeille (1)')
    end

    it 'navigates to the trash page' do
      create(:dossier, :en_construction, :hidden_by_user, user: user)
      create(:deleted_dossier, user_id: user.id)
      visit dossiers_path
      find('.mes-dossiers-header__corbeille').click

      expect(page).to have_current_path(trash_path)
      expect(page).to have_content('Corbeille')
      expect(page).to have_link('Mes dossiers')
      expect(page).to have_link('Historique des dossiers supprimés')
    end

    it 'renders the link with a non-underlined DSFR icon' do
      create(:dossier, :en_construction, :hidden_by_user, user: user)
      visit dossiers_path

      link = find('.mes-dossiers-header__corbeille')
      expect(link[:class]).to include('fr-icon-delete-bin-line')
      expect(link).not_to have_css('span.fr-icon-delete-bin-line')
    end
  end

  describe 'trash page' do
    it 'lists only hidden dossiers' do
      hidden = create(:dossier, :en_construction, :hidden_by_user, user: user)
      visible = create(:dossier, :en_construction, user: user)

      visit trash_path

      expect(page).to have_css("#dossier_#{hidden.id}")
      expect(page).not_to have_css("#dossier_#{visible.id}")
    end

    it 'does not show search or filter UI' do
      create_list(:dossier, 10, :en_construction, :hidden_by_user, user: user)
      visit trash_path

      expect(page).not_to have_selector('input[name=search]')
      expect(page).not_to have_button(text: /Filtrer les dossiers/i)
    end

    it 'links to the deleted dossiers history page' do
      create(:dossier, :en_construction, :hidden_by_user, user: user)
      create(:deleted_dossier, user_id: user.id)
      visit trash_path
      within('.trash-list-header') { click_link 'Historique des dossiers supprimés' }

      expect(page).to have_current_path(deleted_dossiers_path)
    end

    it 'wraps the back-link consistently with the search page' do
      create(:dossier, :en_construction, :hidden_by_user, user: user)
      visit trash_path

      expect(page).to have_css('p.fr-mb-3w a.fr-link', text: 'Mes dossiers')
    end
  end

  describe 'filter panel' do
    before { create_list(:dossier, 11, :en_construction, user: user) }

    it 'opens the filter modal when clicking the filter button' do
      visit dossiers_path
      expect(page).not_to have_selector('#dossiers-filter-modal[open]')
      click_button(text: /Filtrer les dossiers/i)
      expect(page).to have_selector('#dossiers-filter-modal[open]')
    end

    it 'lazy-loads the filter form and counts only when the drawer is opened' do
      visit dossiers_path
      expect(page).to have_selector('#dossiers-filter-modal', visible: :all)

      # The frame must NOT auto-load: no src is set and no form is present until the
      # user opens the drawer (otherwise the count queries would run on every load).
      expect(find('turbo-frame#filter_panel', visible: :all)[:src]).to be_blank
      expect(page).to have_no_selector('#dossiers-filter-modal input[name="state[]"]', visible: :all)

      click_button(text: /Filtrer les dossiers/i)

      # Opening the drawer fetches the frame: the form, its counts and the apply button appear
      expect(page).to have_selector('#dossiers-filter-modal input[name="state[]"]', visible: :all, wait: 5)
      expect(page).to have_button('Afficher les 11 dossiers', wait: 5)
    end

    it 'closes the drawer after applying, then after resetting the filters' do
      create(:dossier, user: user)
      visit dossiers_path
      open_dsfr_modal('#dossiers-filter-modal') { click_button(text: /Filtrer les dossiers/i) }
      within('#dossiers-filter-modal') do
        check('state_en_construction', allow_label_click: true)
      end
      expect(page).to have_css('turbo-frame#filter_panel[complete]:not([busy])', visible: :all)
      within('#dossiers-filter-modal') { click_button('Afficher les 11 dossiers') }

      expect(page).to have_button(text: /Filtrer les dossiers\s*\(1\)/i)
      expect(page).to have_no_selector('#dossiers-filter-modal[open]')

      open_dsfr_modal('#dossiers-filter-modal') { click_button(text: /Filtrer les dossiers/i) }
      within('#dossiers-filter-modal') { click_link('Réinitialiser', wait: 5) }

      expect(page).to have_no_button(text: /Filtrer les dossiers\s*\(1\)/i)
      expect(page).to have_no_selector('#dossiers-filter-modal[open]')
    end
  end

  describe 'active filter with no result' do
    before { create_list(:dossier, 10, :en_construction, user: user) }

    it 'renders the empty state without error' do
      visit dossiers_path(state: ['accepte'])
      expect(page).to have_content(/0 dossier|aucun dossier|Aucun résultat|Aucun dossier ne correspond/i)
    end

    it 'shows a single reset entrypoint' do
      visit dossiers_path(state: ['accepte'])
      expect(page).to have_link('Réinitialiser les filtres', count: 1)
    end
  end

  describe 'active filter chips' do
    pending "TODO: chip removal requires JS interaction inside DSFR modal; filter logic covered by spec/controllers/users/dossiers_controller_spec.rb GET #index"
  end

  describe 'reset filters' do
    pending "TODO: reset requires JS interaction inside DSFR modal; filter logic covered by spec/controllers/users/dossiers_controller_spec.rb GET #index"
  end
end
