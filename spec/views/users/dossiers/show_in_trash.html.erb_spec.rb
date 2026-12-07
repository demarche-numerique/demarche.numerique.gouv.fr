# frozen_string_literal: true

describe 'users/dossiers/show_in_trash', type: :view do
  context 'draft put in trash manually' do
    let(:dossier) { dossiers.brouillon }

    before do
      dossier.update!(hidden_by_user_at: 1.hour.ago, hidden_by_reason: 'user_request')
      assign(:hidden_dossier, dossier)
      render
    end

    it 'displays the title and trash link' do
      expect(rendered).to have_text("Le dossier n°\u00A0#{dossier.id} a été mis à la corbeille")
      expect(rendered).to have_text('Consulter la corbeille')
      expect(rendered).not_to have_text('Si ce dossier')
    end

    it 'links to the trash page' do
      expect(rendered).to have_link('Consulter la corbeille', href: trash_path)
    end

    it 'displays the restore option in a single list' do
      expect(rendered).to have_css('strong', text: 'restaurer')
      expect(rendered).not_to have_text('télécharger')
      expect(rendered).to have_css('.card > ul > li', count: 1)
    end

    it 'renders the explanation markup' do
      expect(rendered).to have_link('corbeille', href: trash_path)
    end
  end

  shared_examples 'both explanations' do
    before do
      dossier.update!(hidden_by_user_at: 1.hour.ago, hidden_by_reason:)
      assign(:hidden_dossier, dossier)
      render
    end

    it 'displays the title and trash link' do
      expect(rendered).to have_text("Le dossier n°\u00A0#{dossier.id} a été mis à la corbeille")
      expect(rendered).to have_text('Consulter la corbeille')
    end

    it 'displays the restore and download options in a single list' do
      expect(rendered).to have_css('strong', text: 'restaurer')
      expect(rendered).to have_css('strong', text: 'télécharger')
      expect(rendered).to have_css('.card > ul > li', count: 2)
    end
  end

  context 'non-brouillon put in trash manually' do
    let(:dossier) { dossiers.en_construction }
    let(:hidden_by_reason) { 'user_request' }

    it_behaves_like 'both explanations'
  end

  context 'draft put in trash automatically' do
    let(:dossier) { dossiers.brouillon }
    let(:hidden_by_reason) { 'expired' }

    it_behaves_like 'both explanations'
  end
end
