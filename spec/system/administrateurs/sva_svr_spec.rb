# frozen_string_literal: true

describe 'Désactiver une règle SVA/SVR' do
  before_all { seed "cases/sva" }

  let(:admin) { administrateurs.default }
  let(:procedure) { procedures.sva }
  let!(:dossier) { create(:dossier, :en_instruction, :with_individual, procedure:, sva_svr_decision_on: 10.days.from_now.to_date) }

  before { login_as(admin.user, scope: :user) }

  scenario 'l’admin confirme sur un écran dédié, puis retrouve la configuration appliquée' do
    visit edit_admin_procedure_sva_svr_path(procedure)

    expect(page).to have_css('h1', text: 'Silence Vaut Accord ou Rejet')
    expect(page).to have_content('Fonctionnement du SVA/SVR')
    expect(page).to have_content("permet l’application de ce principe pour les démarches concernées.")
    expect(page).to have_content('quand un instructeur demande des corrections ou déclare le dossier incomplet (actions Demander une correction et Demander à compléter ).')
    expect(page).to have_link('Texte sur LegiFrance', href: 'https://www.legifrance.gouv.fr/contenu/menu/autour-de-la-loi/sva-silence-vaut-accord')

    click_on 'Désactiver le SVA'

    expect(page).to have_content('Cette désactivation est définitive')
    expect(page).to have_content('dossier déjà déposé et encore en cours')
    expect(page).to have_content(I18n.l(10.days.from_now.to_date, format: :long))

    check 'J’ai compris que ce dossier sera automatiquement accepté à son échéance s’il n’est pas traité avant'
    click_on 'Désactiver définitivement'

    expect(page).to have_content('Le SVA a été désactivé pour les nouveaux dossiers.')

    visit edit_admin_procedure_sva_svr_path(procedure)

    expect(page).to have_content("Le SVA est désactivé depuis le #{I18n.l(procedure.reload.sva_svr_rule_disabled_at, format: :long_with_time)}")
    expect(page).to have_content('1 dossier déposé avant reste soumis au SVA')
    expect(page).not_to have_content('Fonctionnement du SVA/SVR')
  end
end
