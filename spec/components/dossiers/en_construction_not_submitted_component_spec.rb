# frozen_string_literal: true

require "rails_helper"

RSpec.describe Dossiers::EnConstructionNotSubmittedComponent, type: :component do
  let(:dossier) { create(:dossier, :en_construction) }

  subject {
    render_inline(described_class.new(dossier:, user: dossier.user)).to_html
  }

  it { expect(subject).to be_empty }

  context 'when the dossier has changes not yet submitted' do
    before { allow(dossier).to receive(:user_buffer_changes?).and_return(true) }

    it 'renders a small alert with the title as a bold lead' do
      expect(subject).to have_selector('.fr-alert.fr-alert--sm')
      expect(subject).not_to have_selector('.fr-alert__title')
      expect(subject).to have_selector('strong', text: 'Des modifications n’ont pas encore été déposées.')
    end
  end
end
