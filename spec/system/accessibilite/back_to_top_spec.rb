# frozen_string_literal: true

describe "Back to top:", js: true do
  def go_back_to_top_then_press_tab
    execute_script("document.body.style.minHeight = '4000px'; window.scrollTo(0, 2000);")
    find("[aria-label='Retour en haut de page']").send_keys(:enter)
    wait_until { evaluate_script("window.scrollY").zero? }
    send_keys(:tab)
  end

  scenario "keyboard navigation resumes from the site header" do
    login_as instructeurs.default.user, scope: :user
    visit instructeur_procedures_path

    go_back_to_top_then_press_tab

    expect(page).to have_css("header[role='banner'] a:focus")
  end

  scenario "keyboard navigation resumes from the sticky header when it has content" do
    procedure = procedures.individual
    procedure.draft_revision.add_type_de_champ(type_champ: TypeDeChamp.type_champs.fetch(:text), libelle: "Nouveau champ")
    login_as administrateurs.default.user, scope: :user
    visit champs_admin_procedure_path(procedure)

    go_back_to_top_then_press_tab

    expect(page).to have_css("#sticky-header a:focus", text: "Voir les modifications")
  end
end
