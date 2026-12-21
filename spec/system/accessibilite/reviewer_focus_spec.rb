# frozen_string_literal: true

describe 'Keyboard focus on the reviewer procedure list', js: true do
  scenario 'the header, tabs and procedure menu keep the focus outline visible', :aggregate_failures do
    login_as instructeurs.default.user, scope: :user
    visit instructeur_procedures_path

    expect_visible_outline(find('#header-navigation').find_link('Documentation'))
    expect_visible_outline(find_link(href: instructeur_procedures_path(statut: 'en-cours')), bottom: false)

    procedure = procedures.individual
    find("button.fr-nav__btn[aria-controls='mega-menu-#{procedure.id}']").send_keys(:enter)
    find("button[aria-controls='procedure-management-#{procedure.id}']", visible: true).send_keys(:enter)
    expect_visible_outline(find_link(href: stats_instructeur_procedure_path(procedure), visible: true))

    page.current_window.resize_to(375, 812)
    expect_visible_outline(find_link(href: instructeur_procedures_path(statut: 'archivees')), bottom: false)
  end

  def expect_visible_outline(link, bottom: true)
    tab = ENV['PLAYWRIGHT_BROWSER'] == 'webkit' ? [:alt, :tab] : [:tab]
    link.send_keys([:shift, *tab])
    send_keys(tab)
    expect(link).to match_css(':focus-visible')

    visible = page.evaluate_script(<<~JS, link, bottom)
      ((link, bottom) => {
        const style = getComputedStyle(link)
        const outline = parseFloat(style.outlineWidth) + parseFloat(style.outlineOffset)
        const rect = link.getBoundingClientRect()
        for (let parent = link.parentElement; parent; parent = parent.parentElement) {
          if (getComputedStyle(parent).overflow === 'visible') continue
          const box = parent.getBoundingClientRect()
          if (rect.left - outline < box.left || rect.right + outline > box.right) return false
          if (rect.top - outline < box.top || (bottom && rect.bottom + outline > box.bottom)) return false
        }
        return parseFloat(style.outlineWidth) > 0
      })(arguments[0], arguments[1])
    JS
    expect(visible).to be(true), "Focus outline clipped on #{link.text}"
  end
end
