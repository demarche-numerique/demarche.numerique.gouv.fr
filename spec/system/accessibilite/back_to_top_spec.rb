# frozen_string_literal: true

describe "Back to top:", js: true do
  scenario "keyboard focus moves to the skip links" do
    login_as instructeurs.default.user, scope: :user
    visit instructeur_procedures_path
    execute_script("document.body.style.minHeight = '4000px'; window.scrollTo(0, 2000);")

    find("[aria-label='Retour en haut de page']").send_keys(:enter)

    expect(page).to have_css(".fr-skiplinks nav:focus")
    expect(page).to have_no_css("[aria-label='Retour en haut de page']", visible: :visible)

    send_keys(:tab)

    expect(page).to have_css(".fr-skiplinks a:focus", text: "Contenu")
  end
end
