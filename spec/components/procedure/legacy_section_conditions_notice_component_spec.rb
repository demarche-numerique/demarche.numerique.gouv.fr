# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Procedure::LegacySectionConditionsNoticeComponent, type: :component do
  let(:public_type_de_champs) { [{ type: :header_section, level: 1 }, { type: :text }] }
  let(:procedure) { create(:procedure, public_type_de_champs:) }

  let(:modal_html) { rendered_content }

  context 'when the condition of a header section hides its title only' do
    before do
      procedure.update!(section_conditions_enabled: false)
      render_inline(described_class.new(procedure:))
    end

    it_behaves_like 'a labelled DSFR modal', 'enable-section-conditions'

    it 'offers to have it apply to the whole section' do
      expect(page).to have_css('.fr-notice--warning', text: 'ne masque que le titre')
      expect(page).to have_button('En savoir plus')
      expect(page).to have_css("form[action='#{Rails.application.routes.url_helpers.enable_section_conditions_admin_procedure_path(procedure)}']")
      expect(page).to have_button('Appliquer les conditions des titres à leur section')
    end

    context 'without a header section' do
      let(:public_type_de_champs) { [{ type: :text }] }

      it { expect(page).not_to have_css('.fr-notice') }
    end
  end

  context 'when it applies to the whole section already' do
    before { render_inline(described_class.new(procedure:)) }

    it { expect(page).not_to have_css('.fr-notice') }
  end
end
