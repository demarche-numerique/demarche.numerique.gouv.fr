# frozen_string_literal: true

describe 'Reorder labels with a keyboard and a screen reader', js: true do
  let(:procedure) { procedures.individual }

  before do
    procedure.create_generic_labels
    login_as administrateurs.default.user, scope: :user
    visit admin_procedure_labels_path(procedure)
    click_on 'Personnaliser l’ordre'
  end

  def names = all('ol > li [id$="-name"]').map(&:text)

  def button(name)
    page.driver.with_playwright_page { it.get_by_role('button', name:, exact: true) }
  end

  def focused?(locator) = locator.evaluate('el => el === document.activeElement')

  scenario 'each move is announced and keeps the focus' do
    initial = names
    first, second = initial
    total = initial.size

    # the label name comes before its buttons in the DOM
    expect(page).to have_css("ol > li:first-child [id$='-name'] ~ .order-first button", count: 2)

    button("Déplacer vers le haut #{second}").press('Enter')
    expect(page).to have_css('[role=status]', text: "Déplacé à la position 1 sur #{total}", visible: :all)
    expect(names.first(2)).to eq([second, first])
    expect(focused?(button("Déplacer vers le bas #{second}"))).to be(true)

    click_on 'Valider'
    expect(page).to have_text('L’ordre des labels a été mis à jour.')
    expect(procedure.labels.reload.map(&:name).first(2)).to eq([second, first])
  end
end
