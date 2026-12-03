# frozen_string_literal: true

describe 'users/dossiers/expiration_banner', type: :view do
  include DossierHelper

  subject do
    dossier.update_expired_at unless dossier.en_construction?
    render('users/dossiers/expiration_banner', dossier:)
  end

  def expires_at_text(dossier)
    I18n.t("shared.dossiers.header.expires_at.#{dossier.state}",
           date: safe_expiration_date(dossier),
           duree_conservation_totale: dossier.procedure.duree_conservation_dossiers_dans_ds)
  end

  context 'with dossier.brouillon?' do
    let(:dossier) { dossiers.brouillon }

    it 'render estimated expiration date' do
      expect(subject).to have_selector('.expires_at', text: expires_at_text(dossier))
    end
  end

  context 'with dossier.en_construction?' do
    let(:dossier) { dossiers.en_construction }

    it 'does not render any expiration message (#13178)' do
      expect(subject).not_to have_selector('.expires_at')
      expect(subject).not_to have_selector('p.expires_at_en_instruction')
    end
  end

  context 'with dossier.accepte?' do
    let(:dossier) { dossiers.accepte }

    it 'render estimated expiration date' do
      expect(subject).to have_selector('.expires_at', text: expires_at_text(dossier))
    end
  end

  context 'when close to expiration' do
    before { allow(dossier).to receive(:close_to_expiration?).and_return(true) }

    context 'with a brouillon' do
      let(:dossier) { dossiers.brouillon }

      it 'renders the orange callout with the postpone button' do
        expect(subject).to have_selector('.fr-callout.fr-callout--orange-terre-battue')
        expect(subject).to have_selector('#test-user-repousser-expiration')
      end
    end

    context 'with a termine dossier' do
      let(:dossier) { dossiers.accepte }

      it 'renders the orange callout without any action button (download is handled by the header)' do
        expect(subject).to have_selector('.fr-callout.fr-callout--orange-terre-battue')
        expect(subject).not_to have_selector('#test-user-repousser-expiration')
        expect(subject).not_to have_selector('.fr-callout a')
        expect(subject).not_to have_selector('.fr-callout button')
      end
    end
  end
end
