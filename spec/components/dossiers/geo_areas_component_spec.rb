# frozen_string_literal: true

RSpec.describe Dossiers::GeoAreasComponent, type: :component do
  describe 'previews' do
    it 'renders the list of geo areas' do
      render_preview(:default)
      expect(page).to have_css('li', count: 5)
    end

    it 'renders the list of geo areas being edited' do
      render_preview(:editing)
      expect(page).to have_css('input[name=description]', count: 2)
    end
  end
end
