# frozen_string_literal: true

RSpec.describe Dossiers::UserActionsComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:user) { dossier.user }
  let(:component) { described_class.new(dossier:, user:) }

  context 'when the dossier is en construction' do
    let(:dossier) { dossiers.en_construction }

    it 'offers every action to the owner' do
      expect(component).to have_attributes(progress_page?: true, application_page?: true, messaging_page?: true, edit?: true, duplicate?: true, transfer?: true, destroy?: true)
    end

    it 'groups the pages of the dossier first' do
      expect(component.groups).to eq([[:progress_page, :application_page, :messaging_page], [:edit, :duplicate, :transfer], [:destroy]])
    end

    it 'renders the actions' do
      html = render_inline(component)

      expect(html).to have_css('h2', text: "Actions sur le dossier n° #{dossier.id}")
      expect(html).to have_link('Suivre le traitement', href: dossier_path(dossier))
      expect(html).to have_link('Consulter votre dossier', href: demande_dossier_path(dossier))
      expect(html).to have_link('Messagerie administration', href: messagerie_dossier_path(dossier))
      expect(html).to have_link('Modifier le dossier', href: modifier_dossier_path(dossier))
      expect(html).not_to have_link('Commencer un nouveau dossier')
      expect(html).to have_css("form[action='#{clone_dossier_path(dossier)}'] button", text: 'Dupliquer le dossier')
      expect(html).to have_link('Transférer le dossier', href: transferer_dossier_path(dossier))
      expect(html).to have_css("form[action='#{dossier_path(dossier)}'] button", text: 'Mettre à la corbeille')
    end

    context 'for an invited user' do
      let(:user) { users.instructeur }

      before { create(:invite, dossier:, user:) }

      it 'keeps the owner-only actions hidden' do
        expect(component).to have_attributes(progress_page?: true, application_page?: true, messaging_page?: true, edit?: true, duplicate?: false, transfer?: false, destroy?: true)
      end
    end
  end

  context 'when the dossier is a brouillon' do
    let(:dossier) { dossiers.brouillon }

    it 'offers to continue filling it first' do
      expect(component).to have_attributes(continue_draft?: true, edit?: false, duplicate?: true, transfer?: true, destroy?: true)
      expect(component.groups).to eq([[:continue_draft, :duplicate, :transfer], [:destroy]])
    end

    it 'links to the draft' do
      expect(render_inline(component)).to have_link('Continuer à remplir', href: brouillon_dossier_path(dossier))
    end

    it 'has no page to open yet' do
      expect(component).to have_attributes(progress_page?: false, application_page?: false, messaging_page?: false)
    end
  end

  context 'when the dossier is a brouillon on a closed procedure' do
    let(:dossier) { create(:dossier, :brouillon, procedure: procedures.close) }

    it { expect(component.continue_draft?).to be(false) }
  end

  context 'when the dossier is en instruction' do
    let(:dossier) { dossiers.en_instruction }

    it 'can neither be edited nor trashed' do
      expect(component).to have_attributes(edit?: false, duplicate?: true, transfer?: true, destroy?: false)
    end

    it 'drops the empty groups' do
      expect(component.groups).to eq([[:progress_page, :application_page, :messaging_page], [:duplicate, :transfer]])
    end
  end

  context 'when the dossier is accepte' do
    let(:dossier) { dossiers.accepte }

    it 'can be trashed but not edited' do
      expect(component).to have_attributes(edit?: false, destroy?: true)
    end
  end

  context 'when the procedure is closed' do
    let(:dossier) { create(:dossier, :en_construction, procedure: procedures.close) }

    it { expect(component.duplicate?).to be(false) }
  end

  context 'when the procedure is closed and replaced' do
    let(:dossier) { create(:dossier, :en_construction, procedure: create(:procedure, :closed, replaced_by_procedure: procedures.individual)) }

    it { expect(component.duplicate?).to be(true) }
  end
end
