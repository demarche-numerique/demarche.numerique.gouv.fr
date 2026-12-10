# frozen_string_literal: true

describe 'administrateurs/_main_navigation', type: :view do
  let(:administrateur) { administrateurs.default }
  let(:path) { admin_procedures_path }

  before do
    allow(view).to receive(:current_administrateur).and_return(administrateur)
    allow(view).to receive_messages(instructeur_signed_in?: false, administrateur_signed_in?: false, expert_signed_in?: false)
    controller.request.path = path
  end

  subject { render partial: 'administrateurs/main_navigation' }

  it 'lists the admin links in order and marks the procedures list as current' do
    is_expected.to have_css('nav#header-navigation.fr-nav[role="navigation"][aria-label="Menu principal"] ul.fr-nav__list')
    expect(Capybara.string(subject).all('a.fr-nav__link').map(&:text)).to eq(['Mes démarches', 'Annuaire des démarches', 'Documentation'])
    is_expected.to have_link('Mes démarches', href: admin_procedures_path)
    is_expected.to have_css('a[aria-current="true"]', text: 'Mes démarches')
    is_expected.to have_link('Annuaire des démarches', href: all_admin_procedures_path(zone_ids: :admin_default))
    is_expected.not_to have_css('a[aria-current]', text: 'Annuaire des démarches')
    is_expected.to have_link('Documentation', href: ADMINISTRATEUR_TUTORIAL_URL)
    is_expected.not_to have_link('Mon groupe gestionnaire')
  end

  context 'on the procedures directory' do
    let(:path) { all_admin_procedures_path }

    it { is_expected.to have_css('a[aria-current="page"]', text: 'Annuaire des démarches') }
    it { is_expected.not_to have_css('a[aria-current]', text: 'Mes démarches') }
  end

  context 'without zonage' do
    before { allow(Rails.application.config).to receive(:ds_zonage_enabled).and_return(false) }

    it { is_expected.not_to have_link('Annuaire des démarches') }
  end

  context 'when the administrateur belongs to a groupe gestionnaire' do
    let(:path) { admin_groupe_gestionnaire_path }

    before { administrateur.update!(groupe_gestionnaire: create(:groupe_gestionnaire)) }

    it { is_expected.to have_css('a[aria-current="page"]', text: 'Mon groupe gestionnaire') }
  end
end
