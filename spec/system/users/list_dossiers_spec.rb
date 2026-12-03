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
    let!(:target_dossier) { create(:dossier, :en_construction, user: user) }

    before { create_list(:dossier, 5, :en_construction, user: user) }

    it 'shows result title and back link' do
      visit dossiers_path(search: target_dossier.id.to_s)

      expect(page).to have_content('Résultat de la recherche pour')
      expect(page).to have_link('Mes dossiers', href: dossiers_path)
    end
  end

  describe 'mobile search panel' do
    let!(:target_dossier) { create(:dossier, :en_construction, user: user) }

    before { create_list(:dossier, 11, :en_construction, user: user) }

    it 'opens the panel and runs a search' do
      Capybara.page.current_window.resize_to(375, 812)
      visit dossiers_path

      expect(page).not_to have_selector('.user-search-bar__form input[name=search]', visible: true)

      find('.user-search-bar__search-trigger').click

      within('#dossiers-search-modal') do
        fill_in 'search-mobile', with: target_dossier.id.to_s
        click_button('Rechercher')
      end

      expect(page).to have_content('Résultat de la recherche pour')
      expect(page).to have_link('Mes dossiers', href: dossiers_path)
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

    it 'applies from the drawer, then closes it and focuses the filter button' do
      visit dossiers_path
      click_button(text: /Filtrer les dossiers/i)
      within('#dossiers-filter-modal') do
        check('state_en_construction', allow_label_click: true)
      end
      expect(page).to have_css('turbo-frame#filter_panel[complete]:not([busy])', visible: :all)
      within('#dossiers-filter-modal') { click_button('Afficher les 11 dossiers', wait: 5) }

      expect(page).not_to have_content(/content missing/i)
      expect(page).to have_button(text: /Filtrer les dossiers\s*\(1\)/i)
      expect_filter_drawer_closed_with_focus_on_its_button
    end

    it 'closes the drawer and focuses the filter button once the filters are reset' do
      visit dossiers_path(state: ['en_construction'])
      click_button(text: /Filtrer les dossiers/i)
      within('#dossiers-filter-modal') { click_link('Réinitialiser', wait: 5) }

      expect(page).to have_no_button(text: /Filtrer les dossiers\s*\(1\)/i)
      expect_filter_drawer_closed_with_focus_on_its_button
    end

    def expect_filter_drawer_closed_with_focus_on_its_button
      expect(page).to have_no_selector('#dossiers-filter-modal[open]')
      expect(page).to have_selector('button[aria-controls="dossiers-filter-modal"][data-fr-opened]:focus', visible: :all)
    end
  end

  describe 'filter panel reset back to the simple list' do
    before { create_list(:dossier, 3, :en_construction, user: user) }

    it 'focuses the heading since the filter button is gone' do
      visit dossiers_path(state: ['en_construction'])
      click_button(text: /Filtrer les dossiers/i)
      within('#dossiers-filter-modal') { click_link('Réinitialiser', wait: 5) }

      expect(page).to have_no_button(text: /Filtrer les dossiers/i)
      expect(page).to have_no_selector('#dossiers-filter-modal[open]')
      expect(page).to have_selector('h1:focus')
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
