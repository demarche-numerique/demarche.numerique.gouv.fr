# frozen_string_literal: true

describe Champs::PieceJustificativeController, type: :controller do
  let(:user) { users.usager }
  let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :piece_justificative }], private_type_de_champs: [{ type: :piece_justificative }]) }
  let(:dossier) { create(:dossier, user: user, procedure: procedure) }
  let(:champ) { dossier.public_root_champs.first }

  describe 'ensure_legitimate_access' do
    let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :text }]) }
    let(:dossier) { create(:dossier, user: user, procedure: procedure) }
    let(:champ) { dossier.public_root_champs.first }

    before { sign_in user }

    it 'returns not found when the champ is not a piece_justificative' do
      put :update, params: { dossier_id: champ.dossier_id, public_id: champ.public_id }, format: :turbo_stream
      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'dossier state guard' do
    before { sign_in user }

    context 'when the dossier is en_instruction' do
      let(:dossier) { create(:dossier, :en_instruction, user: user, procedure: procedure) }
      let(:champ) { dossier.public_root_champs.first }

      it 'returns not found' do
        put :update, params: { dossier_id: champ.dossier_id, public_id: champ.public_id }, format: :turbo_stream
        expect(response).to have_http_status(:not_found)
      end
    end

    context 'when the dossier is accepte' do
      let(:dossier) { create(:dossier, :accepte, user: user, procedure: procedure) }
      let(:champ) { dossier.public_root_champs.first }

      it 'returns not found' do
        put :update, params: { dossier_id: champ.dossier_id, public_id: champ.public_id }, format: :turbo_stream
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe 'private champ scope restriction' do
    before { sign_in user }

    context 'when a non-instructeur user tries to access a private champ' do
      let(:dossier) { create(:dossier, user: user, procedure: procedure) }
      let(:champ) { dossier.private_root_champs.first }

      it 'returns not found' do
        put :update, params: { dossier_id: champ.dossier_id, public_id: champ.public_id }, format: :turbo_stream
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe '#update in a repetition with min items' do
    render_views
    before do
      sign_in user
      procedure.active_revision.public_root_type_de_champs.first.update!(limit_repetitions: '1', min_repetitions: '1')
    end

    let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :repetition, mandatory: true, children: [{ type: :piece_justificative }] }]) }
    let(:child) { dossier.public_root_champs.first.rows.first.flat_children.first }
    let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

    it 'dispatches the limits respected event once the file makes the row filled' do
      put :update, params: { dossier_id: dossier.id, public_id: child.public_id, blob_signed_id: file }, format: :turbo_stream

      expect(response.body).to include('repetition:limits-respected')
    end
  end

  describe 'a row whose repetition was emptied and became a text in the draft revision' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :repetition, children: [{ type: :piece_justificative }] }]) }
    let(:dossier) { create(:dossier, user:, procedure:) }
    let!(:child) { dossier.public_root_champs.first.rows.first.flat_children.first }

    before do
      sign_in user
      draft = procedure.draft_revision
      repetition = draft.find_and_ensure_exclusive_use(draft.public_root_type_de_champs.first.stable_id)
      # a repetition holding types de champ keeps its type
      repetition.flat_children.each { draft.remove_type_de_champ(it.stable_id) }
      draft.update_type_de_champ(draft.type_de_champ(repetition.stable_id).becomes_type('text'), type_champ: 'text')
    end

    it 'is out of the revision' do
      get :template, params: { dossier_id: dossier.id, public_id: child.public_id }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe '#update in a row removed while the file was uploading' do
    let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :repetition, children: [{ type: :piece_justificative }] }]) }
    let(:repetition) { dossier.public_root_champs.first }
    let(:row_id) { repetition.row_ids.first }
    let(:public_id) { TypeDeChamp.public_id(repetition.type_de_champ.children.first.stable_id, row_id) }
    let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

    before do
      sign_in user
      repetition.remove_row(row_id, updated_by: user.email)
    end

    it 'drops the input of the removed row' do
      put :update, params: { dossier_id: dossier.id, public_id:, blob_signed_id: file }, format: :turbo_stream

      expect(response.body).to include(%(<turbo-stream action="remove" targets="##{TypeDeChamp.html_id(public_id)}">))
      expect(dossier.reload.champ_data.where(row_id:).filter(&:piece_justificative?)).to all(satisfy { !it.piece_justificative_file.attached? })
    end
  end

  describe '#update in a row' do
    let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :repetition, children: [{ type: :piece_justificative, stable_id: 903 }] }]) }
    let(:dossier) { create(:dossier, :en_construction, user:, procedure:) }
    let(:repetition_type_de_champ) { procedure.active_revision.public_root_type_de_champs.first }
    let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

    before { sign_in user }

    it 'writes the champ of a row added since submission, on the user buffer stream' do
      row_id = dossier.with_update_stream(user) { dossier.repetition_add_row(repetition_type_de_champ, updated_by: user.email) }

      put :update, params: { dossier_id: dossier.id, public_id: TypeDeChamp.public_id(903, row_id), blob_signed_id: file }, format: :turbo_stream

      expect(response).to have_http_status(:ok)
      expect(dossier.champ_data.reload.find { it.public_id == TypeDeChamp.public_id(903, row_id) }).to have_attributes(stream: Dossier::USER_BUFFER_STREAM)
    end

    it 'drops the input of a row the dossier does not have, without writing it' do
      public_id = TypeDeChamp.public_id(903, ULID.generate)

      expect { put :update, params: { dossier_id: dossier.id, public_id:, blob_signed_id: file }, format: :turbo_stream }
        .not_to change { dossier.champ_data.count }
      expect(response.body).to include(%(turbo-stream action="remove"))
    end
  end

  describe '#update in a repetition with min items edited in the user buffer stream' do
    include Logic
    render_views

    let(:procedure) do
      children = [
        { type: :drop_down_list, libelle: 'type', stable_id: 901, mandatory: false, options: ['oui', 'non'] },
        { type: :text, libelle: 'detail', stable_id: 902, mandatory: true, condition: ds_eq(champ_value(901), constant('oui')) },
        { type: :piece_justificative, libelle: 'pj', stable_id: 903, mandatory: false },
      ]
      create(:procedure, :published, public_type_de_champs: [{ type: :repetition, mandatory: true, libelle: 'bloc', stable_id: 900, children: }])
        .tap { it.active_revision.public_root_type_de_champs.first.update!(limit_repetitions: '1', min_repetitions: '1') }
    end
    let(:dossier) { create(:dossier, user:, procedure:) }
    let(:repetition_type_de_champ) { procedure.active_revision.public_root_type_de_champs.first }
    let(:children) { procedure.active_revision.type_de_champ(repetition_type_de_champ.stable_id).flat_children }
    let(:row_id) { dossier.champ(repetition_type_de_champ.public_id(nil)).row_ids.first }
    let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

    before do
      sign_in user
      dossier.champ_for_update(children.first, row_id:, updated_by: user.email).update!(value: 'non')
      dossier.champ_for_update(children.second, row_id:, updated_by: user.email).update!(value: '')
      dossier.update_columns(state: 'en_construction', en_construction_at: Time.zone.now, depose_at: Time.zone.now)
      buffered = DossierPreloader.load_one(Dossier.find(dossier.id))
      buffered.with_update_stream(user)
      buffered.champ_for_update(children.first, row_id:, updated_by: user.email).update!(value: 'oui')
      buffered.champ_for_update(children.second, row_id:, updated_by: user.email).update!(value: '')
    end

    it 'evaluates the block on the buffer stream, where the row misses a mandatory value' do
      put :update, params: { dossier_id: dossier.id, public_id: TypeDeChamp.public_id(903, row_id), blob_signed_id: file }, format: :turbo_stream

      expect(response.body).not_to include('repetition:limits-respected')
    end
  end

  describe '#update' do
    render_views
    before { sign_in user }

    subject do
      put :update, params: {
        dossier_id: champ.dossier_id,
        public_id: champ.public_id,
        blob_signed_id: file,
      }.compact, format: :turbo_stream
    end

    context 'when the file is valid and then champ use external_data' do
      let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

      before do
        allow_any_instance_of(Champs::PieceJustificativeChamp).to receive(:has_async_external_data?).and_return(true)
      end

      it 'handles the file upload correctly' do
        aggregate_failures do
          expect { subject }
            .to change { dossier.reload.last_champ_updated_at }
          champ.reload
          expect(champ.piece_justificative_file.attached?).to be true
          expect(champ.piece_justificative_file[0].filename).to eq('piece_justificative_0.pdf')
          expect(champ).to be_waiting_for_job
          expect(response.status).to eq(200)
          expect(response.body).to include("<turbo-stream action=\"replace\" target=\"#{champ.input_group_id}\">")
        end
      end
    end

    context 'when the champ uses external_data but is already fetched with another file' do
      let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

      before do
        allow_any_instance_of(Champs::PieceJustificativeChamp).to receive(:has_async_external_data?).and_return(true)
        champ.update_column(:external_state, :fetched)
      end

      it 'does not transition the champ out of fetched' do
        subject
        expect(response.status).to eq(200)
        expect(champ.reload).to be_fetched
      end
    end

    context 'when the champ is private and the dossier is not brouillon' do
      let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }
      let(:instructeur) { instructeurs.default }
      let!(:dossier) { create(:dossier, :en_construction, user: user, procedure: procedure) }
      let!(:champ) { dossier.private_root_champs.first }

      before do
        instructeur.assign_to_procedure(procedure)
        sign_in instructeur.user
      end

      it 'updates dossier.last_champ_private_updated_at' do
        expect { subject }.to change { dossier.reload.last_champ_private_updated_at }
      end
    end

    context 'when the champ is public and the dossier is en_construction' do
      let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }
      let!(:dossier) { create(:dossier, :en_construction, user: user, procedure: procedure) }
      let!(:champ) { dossier.public_root_champs.first }

      it 'renders the footer with submit button' do
        subject
        expect(response.body).to include('Déposer les modifications')
      end
    end

    context 'accessibility feedback after a successful upload (#13104)' do
      let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

      it 'emits a focus action targeting the delete link of the newly added attachment' do
        subject
        attachment = champ.reload.piece_justificative_file.attachments.last
        expect(response.body).to include(%(<turbo-stream action="focus" targets="#persisted_row_attachment_#{attachment.id} [data-attachment-delete-button]">))
      end

      it 'does not push any aria-live announcement for a plain PJ (no visual equivalent)' do
        subject
        expect(response.body).not_to include(%(<turbo-stream action="update" target="#{champ.focusable_input_id}-aria-live">))
      end
    end

    context 'when the champ is a RIB whose content analysis is pending (#13104)' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :piece_justificative, nature: 'rib' }]) }
      let(:dossier) { create(:dossier, user: user, procedure: procedure) }
      let(:champ) { dossier.public_root_champs.first }
      let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

      before do
        allow_any_instance_of(Champs::PieceJustificativeChamp).to receive(:has_async_external_data?).and_return(true)
        allow_any_instance_of(Champs::PieceJustificativeChamp).to receive(:fetch_later!)
        allow_any_instance_of(Champs::PieceJustificativeChamp).to receive(:idle?).and_return(false)
        allow_any_instance_of(Champs::PieceJustificativeChamp).to receive(:pending?).and_return(true)
      end

      it 'announces the OCR status inside the champ’s persistent live region' do
        subject
        doc = Nokogiri::HTML5.fragment(response.body)
        region = doc.css(%(turbo-stream[action="update"][target="#{champ.focusable_input_id}-aria-live"]))
        expect(region).to be_present
        expect(region.text).to include('Contenu du fichier en cours')
      end
    end

    context 'when the champ is a child of a repetition' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :repetition, children: [{ type: :piece_justificative }] }]) }
      let(:champ) do
        repetition = dossier.revision.public_root_type_de_champs.first
        child = dossier.revision.type_de_champ(repetition.stable_id).flat_children.first
        dossier.champ_for_update(child, row_id: dossier.champ(repetition.public_id(nil)).row_ids.first, updated_by: user.email)
      end
      let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }

      it 'attaches the file to the champ of its row' do
        subject
        expect(champ.reload.piece_justificative_file.attached?).to be true
      end

      context 'when a page rendered before the deploy sends the row in the query' do
        subject do
          put :update, params: { dossier_id: champ.dossier_id, public_id: champ.stable_id, row_id: champ.row_id, blob_signed_id: file }, format: :turbo_stream
        end

        it 'still attaches the file to the champ of its row' do
          subject
          expect(champ.reload.piece_justificative_file.attached?).to be true
        end
      end
    end

    context 'when the file is invalid' do
      let(:file) { fixture_file_upload('spec/fixtures/files/invalid_file_format.json', 'bad/bad') }

      it 'doesn’t attach the file' do
        subject
        expect(champ.reload.piece_justificative_file.attached?).to be false
      end

      it 'renders an error' do
        subject
        expect(response.status).to eq(422)
        expect(response.header['Content-Type']).to include('application/json')
        expect(response.parsed_body).to eq({ 'errors' => ['Le champ « Piece justificative file » n’est pas d’un type accepté (bad/bad).'] })
      end
    end
  end

  describe '#template' do
    before { freeze_time }

    subject do
      get :template, params: {
        dossier_id: champ.dossier_id,
        public_id: champ.public_id,
      }
    end

    context "user signed in" do
      before { sign_in user }

      it 'redirects to the template' do
        subject
        expect(response).to redirect_to(rails_blob_url(champ.type_de_champ.piece_justificative_template.blob, disposition: 'attachment'))
      end

      context 'when the template is no longer attached to the dossier revision' do
        before do
          champ.type_de_champ.piece_justificative_template.purge
          request.env['HTTP_REFERER'] = brouillon_dossier_url(dossier)
        end

        it 'redirects back with an alert' do
          subject
          expect(response).to redirect_to(brouillon_dossier_url(dossier))
          expect(flash.alert).to eq("Le modèle de pièce justificative n’est plus disponible.")
        end

        context 'when the link is opened without a referer' do
          before { request.env.delete('HTTP_REFERER') }

          it 'redirects to the root url' do
            subject
            expect(response).to redirect_to(root_url)
          end
        end
      end
    end

    context "another user signed in" do
      before { sign_in users.instructeur }

      it "should not share template url" do
        subject
        expect(response).to have_http_status(:not_found)
      end
    end

    context "user anonymous" do
      it 'does not redirect to the template' do
        subject
        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end
end
