# frozen_string_literal: true

describe 'Reorder labels with a keyboard and a screen reader', js: true do
  let(:procedure) { procedures.individual }

  before do
    procedure.create_generic_labels
    login_as administrateurs.default.user, scope: :user
    visit order_positions_admin_procedure_labels_path(procedure)
  end

  def names = all('ol > li [id$="-name"]').map(&:text)

  def button(name)
    page.driver.with_playwright_page { it.get_by_role('button', name:, exact: true) }
  end

  def focused?(locator) = locator.evaluate('el => el === document.activeElement')

  scenario 'each move is announced and keeps the focus' do
    first, second, third = names
    total = procedure.labels.size

    # the label name comes before its buttons in the DOM
    expect(page).to have_css("ol > li:first-child [id$='-name'] ~ .order-first button", count: 2)

    button("Déplacer vers le haut #{second}").press('Enter')
    expect(page).to have_css('[role=status]', text: "#{second} : déplacé à la position 1 sur #{total}", visible: :all)
    expect(names.first(2)).to eq([second, first])
    expect(focused?(button("Déplacer vers le bas #{second}"))).to be(true)

    # a middle card: neither button gets disabled, the focus stays put
    button("Déplacer vers le bas #{first}").press('Enter')
    expect(page).to have_css('[role=status]', text: "#{first} : déplacé à la position 3 sur #{total}", visible: :all)
    expect(names.first(3)).to eq([second, third, first])
    expect(focused?(button("Déplacer vers le bas #{first}"))).to be(true)

    click_on 'Valider'
    expect(page).to have_text('L’ordre des labels a été mis à jour.')
    expect(procedure.labels.reload.map(&:name).first(3)).to eq([second, third, first])
  end

  scenario 'moves the first label down and saves from the fixed footer' do
    first, second = procedure.labels.first(2)

    within('.fr-card', match: :first) { click_button 'Déplacer vers le bas' }
    # the move is animated: wait for the cards to swap before submitting
    expect(page).to have_css('form .fr-card:first-of-type', text: second.name)

    within('.fixed-footer') { click_button 'Valider' }

    expect(page).to have_text('L’ordre des labels a été mis à jour.')
    expect(procedure.labels.reload.first(2)).to eq([second, first])
  end
end
