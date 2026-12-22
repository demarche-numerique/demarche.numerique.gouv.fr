# frozen_string_literal: true

RSpec.describe Dossiers::FormattedDateWithBadgeComponent, type: :component do
  subject { render_inline(described_class.new(etablissement:)) }

  let(:etablissement) { Etablissement.new(siret: '41816609600051', entreprise_etat_administratif: 'actif', **attributes) }

  context 'when the etablissement is closed but its entreprise is still active' do
    let(:attributes) { { etat_administratif: 'fermé', date_fermeture: Date.new(2016, 11, 28) } }

    it { is_expected.to have_css('.fr-badge.fr-badge--error', text: 'fermé le 28 novembre 2016') }
  end

  context 'when the etablissement is open' do
    let(:attributes) { { etat_administratif: 'actif' } }

    it { is_expected.to have_css('.fr-badge.fr-badge--success', text: 'en activité') }
  end
end
