# frozen_string_literal: true

RSpec.describe Dropdown::MenuComponent, type: :component do
  subject do
    render_inline(described_class.new(wrapper: :div, menu_options: { id: 'my-menu' }, role:)) do |menu|
      menu.with_button_inner_html { 'Actions' }
      if with_form
        menu.with_form { '<form></form>'.html_safe }
      else
        menu.with_item { '<a href="#" role="menuitem">Item</a>'.html_safe }
      end
    end
  end

  let(:role) { nil }
  let(:with_form) { false }

  context 'with menu items' do
    it 'follows the menu button pattern' do
      expect(subject).to have_selector('button[aria-haspopup="menu"][aria-expanded="false"][aria-controls="my-menu"]')
      expect(subject).to have_selector('#my-menu[role="menu"] ul[role="none"] > li[role="none"] > [role="menuitem"]')
    end
  end

  context 'with a form' do
    let(:with_form) { true }

    it 'follows the disclosure pattern' do
      expect(subject).to have_selector('button[aria-expanded="false"][aria-controls="my-menu"]:not([aria-haspopup])')
      expect(subject).to have_selector('#my-menu[role="region"]')
    end
  end

  context 'with wrapper, button and menu options' do
    subject do
      render_inline(described_class.new(
        wrapper: :li,
        wrapper_options: { class: 'extra', data: { controller: 'other' } },
        button_options: { class: 'fr-btn--sm', disabled: true, title: 'Export', data: { turbo: 'false' } },
        menu_options: { id: 'my-menu', class: 'wide' }
      )) do |menu|
        menu.with_button_inner_html { 'Actions' }
        menu.with_item { 'Item' }
      end
    end

    it 'renders the wrapper, the button and the menu with their options' do
      expect(subject).to have_selector('li.dropdown.extra[data-controller="menu-button other"]')
      expect(subject).to have_selector('button#my-menu_button.fr-btn.dropdown-button.fr-btn--sm[disabled][title="Export"][data-menu-button-target="button"][data-turbo="false"]', text: 'Actions')
      expect(subject).to have_selector('button > span.fr-ml-2v[aria-hidden="true"]', visible: :all)
      expect(subject).to have_selector('div#my-menu.dropdown-content.wide[data-menu-button-target="menu"][aria-labelledby="my-menu_button"][tabindex="-1"] > ul.dropdown-items > li', text: 'Item')
    end
  end

  context 'with an explicit region role' do
    let(:role) { :region }

    it 'follows the disclosure pattern and keeps the list semantics' do
      expect(subject).to have_selector('button[aria-expanded="false"]:not([aria-haspopup])')
      expect(subject).to have_selector('ul.dropdown-items:not([role]) > li:not([role])')
    end
  end
end
