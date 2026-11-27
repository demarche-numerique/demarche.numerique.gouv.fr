# frozen_string_literal: true

describe Instructeurs::ExportBannersController, type: :controller do
  render_views

  let(:instructeur) { instructeurs.default }
  let(:procedure) { procedures.individual }
  let(:gi) { procedure.defaut_groupe_instructeur }
  let!(:export) { create(:export, :pending, groupe_instructeurs: [gi], user_profile: instructeur) }

  before do
    instructeur.request_export!(export)
    sign_in(instructeur.user)
  end

  describe '#polling' do
    it 'replaces the banner' do
      get :polling, format: :turbo_stream

      expect(response.body).to include('turbo-stream action="replace" target="export-banner"')
      expect(response.body).to include('Votre dernier export est en cours de création.')
    end

    it 'does not move the focus' do
      get :polling, format: :turbo_stream

      expect(response.body).not_to include('action="focus"')
    end

    it 'hides a ready colleague export of a ProConnect restricted procedure without a ProConnect session' do
      colleague = create(:instructeur, groupe_instructeurs: [gi])
      colleague_export = create(:export, groupe_instructeurs: [gi], user_profile: colleague)
      colleague_export.file.attach(io: StringIO.new('x'), filename: 'e.csv')
      colleague_export.update!(job_status: :generated)
      instructeur.update!(export_banner_requested_export: nil)
      procedure.update!(pro_connect_restriction: :instructeurs)

      get :polling, format: :turbo_stream

      expect(response.body).to include('turbo-stream action="replace" target="export-banner"')
      expect(response.body).not_to include(colleague_export.file.url)
      expect(response.body).not_to include('est prêt')
    end
  end

  describe '#destroy' do
    it 'dismisses the banner and empties it' do
      expect { delete :destroy, params: { export_id: export.id }, format: :turbo_stream }
        .to change { instructeur.reload.export_banner_dismissed_at }

      expect(instructeur.export_banner_requested_export).to eq(export)
      expect(instructeur.export_banner_requested_export_muted).to be(true)
      expect(response.body).to include('turbo-stream action="update" target="export-banner"')
      expect(response.body).not_to include('action="focus"')
    end

    it 'leaves the requested export alone when closing a banner it did not show' do
      other = create(:export, :pending, groupe_instructeurs: [gi])

      expect { delete :destroy, params: { export_id: other.id }, format: :turbo_stream }
        .to change { instructeur.reload.export_banner_dismissed_at }

      expect(instructeur.export_banner_requested_export).to eq(export)
      expect(instructeur.export_banner_requested_export_muted).to be(false)
    end

    it 'redirects back without JavaScript' do
      request.env['HTTP_REFERER'] = instructeur_procedure_path(procedure)

      delete :destroy, params: { export_id: export.id }

      expect(response).to redirect_to(instructeur_procedure_path(procedure))
    end
  end
end
