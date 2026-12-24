# frozen_string_literal: true

describe Users::DossiersController, type: :controller do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { users.usager }

  describe 'before_actions' do
    it 'are present' do
      before_actions = Users::DossiersController
        ._process_action_callbacks
        .filter { |process_action_callbacks| process_action_callbacks.kind == :before }
        .map(&:filter)

      expect(before_actions).to include(:ensure_ownership!, :ensure_ownership_or_invitation!)
    end
  end

  describe 'set_sentry_dossier_from_params' do
    before do
      allow(Sentry).to receive(:set_tags)
      @request.path_parameters = path_parameters
      @controller.send(:set_sentry_dossier_from_params)
    end

    context 'on /dossiers/:id' do
      let(:path_parameters) { { id: '42' } }

      it { expect(Sentry).to have_received(:set_tags).with(dossier: '42') }
    end

    context 'on /users/dossiers/:dossier_id/repousser-expiration' do
      let(:path_parameters) { { dossier_id: '42' } }

      it { expect(Sentry).to have_received(:set_tags).with(dossier: '42') }
    end
  end

  shared_examples_for 'does not redirect nor flash' do
    before { @controller.send(ensure_authorized) }

    it do
      expect(@controller).not_to have_received(:redirect_to)
      expect(flash.alert).to eq(nil)
    end
  end

  shared_examples_for 'redirects and flashes' do
    before { @controller.send(ensure_authorized) }

    it do
      expect(@controller).to have_received(:redirect_to).with(root_path)
      expect(flash.alert).to include("Vous n’avez pas accès à ce dossier")
    end
  end

  describe '#ensure_ownership!' do
    let(:user) { create(:user) }
    let(:asked_dossier) { create(:dossier) }
    let(:ensure_authorized) { :ensure_ownership! }

    before do
      @controller.params = @controller.params.merge(dossier_id: asked_dossier.id)
      allow(@controller).to receive(:redirect_to)
    end

    context 'when a user asks for their own dossier' do
      before do
        expect(@controller).to receive(:current_user).and_return(user)
      end

      let(:asked_dossier) { create(:dossier, user: user) }

      it_behaves_like 'does not redirect nor flash'
    end

    context 'when a user asks for another dossier' do
      before do
        expect(@controller).to receive(:current_user).twice.and_return(user)
      end

      it_behaves_like 'redirects and flashes'
    end

    context 'when an invite asks for a dossier where they were invited' do
      before do
        expect(@controller).to receive(:current_user).twice.and_return(user)
        create(:invite, dossier: asked_dossier, user: user)
      end

      it_behaves_like 'redirects and flashes'
    end

    context 'when an invite asks for another dossier' do
      before do
        expect(@controller).to receive(:current_user).twice.and_return(user)
        create(:invite, dossier: create(:dossier), user: user)
      end

      it_behaves_like 'redirects and flashes'
    end
  end

  describe '#ensure_ownership_or_invitation!' do
    let(:asked_dossier) { create(:dossier) }
    let(:ensure_authorized) { :ensure_ownership_or_invitation! }

    before do
      @controller.params = @controller.params.merge(dossier_id: asked_dossier.id)
      allow(@controller).to receive(:redirect_to)
    end

    context 'when a user asks for their own dossier' do
      before do
        expect(@controller).to receive(:current_user).and_return(user)
      end

      let(:asked_dossier) { create(:dossier, user: user) }

      it_behaves_like 'does not redirect nor flash'
    end

    context 'when a user asks for another dossier' do
      before do
        expect(@controller).to receive(:current_user).twice.and_return(user)
      end

      it_behaves_like 'redirects and flashes'
    end

    context 'when an invite asks for a dossier where they were invited' do
      before do
        expect(@controller).to receive(:current_user).and_return(user)
        create(:invite, dossier: asked_dossier, user: user)
      end

      it_behaves_like 'does not redirect nor flash'
    end

    context 'when an invite asks for another dossier' do
      before do
        expect(@controller).to receive(:current_user).twice.and_return(user)
        create(:invite, dossier: create(:dossier), user: user)
      end

      it_behaves_like 'redirects and flashes'
    end
  end

  describe 'attestation' do
    before { sign_in(user) }

    context 'when a dossier has an attestation' do
      let(:dossier) { create(:dossier, :accepte, attestation: create(:attestation, :with_pdf), user: user) }

      it 'redirects to attestation pdf' do
        get :attestation, params: { id: dossier.id }
        expect(response.location).to match '/rails/active_storage/disk/'
      end

      context 'when the dossier is expired by automatic' do
        before do
          dossier.hide_and_keep_track!(:automatic, :expired)
        end

        it 'redirects to attestation pdf' do
          get :attestation, params: { id: dossier.id }
          expect(response.location).to match '/rails/active_storage/disk/'
        end
      end
    end
  end

  describe 'justificatif_motivation' do
    let(:dossier) { dossiers.accepte }

    before do
      dossier.justificatif_motivation.attach(fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf'))
      dossier.justificatif_motivation.blob.update!(virus_scan_result: ActiveStorage::VirusScanner::SAFE)
    end

    subject { get :justificatif_motivation, params: { id: dossier.id } }

    context 'as the owner' do
      before { sign_in(users.usager) }

      it { expect(subject.location).to match '/rails/active_storage/disk/' }

      context 'when the dossier is expired' do
        before { dossier.hide_and_keep_track!(:automatic, :expired) }

        it { expect(subject.location).to match '/rails/active_storage/disk/' }
      end

      context 'when the virus scan is pending' do
        before { dossier.justificatif_motivation.blob.update!(virus_scan_result: ActiveStorage::VirusScanner::PENDING) }

        it do
          expect(subject).to redirect_to(dossier_path(dossier))
          expect(flash.notice).to eq("Le document justificatif est en cours d’analyse antivirus, réessayez dans quelques minutes.")
        end
      end

      context 'when the justificatif is infected' do
        before { dossier.justificatif_motivation.blob.update!(virus_scan_result: ActiveStorage::VirusScanner::INFECTED) }

        it do
          expect(subject).to redirect_to(dossier_path(dossier))
          expect(flash.notice).to eq("Le document justificatif n’est pas disponible.")
        end
      end
    end

    context 'as an invited user' do
      before do
        create(:invite, dossier:, user: users.admin)
        sign_in(users.admin)
      end

      it { expect(subject.location).to match '/rails/active_storage/disk/' }
    end

    context 'as another user' do
      before { sign_in(users.instructeur) }

      it { expect(subject).to redirect_to(root_path) }
    end

    context 'when not signed in' do
      it { expect(subject).to redirect_to(new_user_session_path) }
    end
  end

  describe 'GET #index' do
    let(:user) { create(:user) }
    before { sign_in(user) }

    it 'assigns @filter as a DossierFilterService' do
      get :index
      expect(assigns(:filter)).to be_a(Users::DossierFilterService)
    end

    it 'assigns @dossiers paginated to 25 per page' do
      create_list(:dossier, 30, :en_construction, user: user)
      get :index
      expect(assigns(:dossiers).size).to eq(25)
    end

    it 'assigns @corbeille_count' do
      create(:dossier, user: user, hidden_by_user_at: Time.current)
      create(:dossier, user: user, hidden_by_expired_at: Time.current)
      get :index
      expect(assigns(:corbeille_count)).to eq(2)
    end

    it 'assigns @pending_transfers_count' do
      get :index
      expect(assigns(:pending_transfers_count)).to be_a(Integer)
    end

    context 'user buffer changes prefilter' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [{}]) }
      let!(:dossier_with_changes) { create(:dossier, :en_construction, user:, procedure:) }
      let!(:dossier_without_changes) { create(:dossier, :en_construction, user:, procedure:) }
      let!(:dossier_brouillon) { create(:dossier, user:, procedure:) }

      before do
        dossier_with_changes.with_update_stream(user) do
          dossier_with_changes
            .champ_for_update(dossier_with_changes.revision.public_root_type_de_champs.first, updated_by: user.email)
            .update!(value: 'nouvelle valeur')
        end
      end

      it 'flags only en_construction dossiers with unsubmitted user changes' do
        get :index
        expect(assigns(:dossier_ids_with_user_buffer_changes)).to eq(Set[dossier_with_changes.id])
      end
    end

    context 'filter panel-only request' do
      before { create_list(:dossier, 6, :en_construction, user: user) }

      it 'skips the dossier list workload when the filter_panel param is set' do
        get :index, params: { filter_panel: '1' }
        expect(assigns(:filter)).to be_present
        expect(assigns(:procedures_for_select)).to be_present
        expect(assigns(:dossiers)).to be_nil
        expect(assigns(:total_count)).to be_nil
      end

      it 'renders the dossier list for a normal request (no filter_panel param)' do
        get :index
        expect(assigns(:dossiers)).to be_present
      end
    end

    context 'simple list threshold' do
      it 'shows the simple list with up to 5 dossiers' do
        create_list(:dossier, 5, :en_construction, user: user)
        get :index
        expect(assigns(:show_simple_list)).to be(true)
      end

      it 'shows the full list (search and filters) from 6 dossiers' do
        create_list(:dossier, 6, :en_construction, user: user)
        get :index
        expect(assigns(:show_simple_list)).to be(false)
      end
    end

    context 'personnalisation link' do
      it 'shows the link for a user above the threshold through invitations only' do
        create_list(:dossier, 6, :en_construction).each do |dossier|
          create(:invite, dossier:, user:)
        end
        get :index
        expect(assigns(:show_personnalisation_link)).to be(true)
      end
    end

    it 'passes filter params to the service' do
      get :index, params: { state: ['en_construction'], alert: ['a_corriger'], procedure_id: '42' }
      expect(assigns(:filter)).to be_a(Users::DossierFilterService)
      expect(response).to have_http_status(:ok)
    end

    context 'cross-user isolation' do
      let!(:own_dossier) { create(:dossier, :en_construction, user: user) }
      let!(:other_user_dossier) { create(:dossier, :en_construction) }

      it 'does not list another user dossiers' do
        get :index
        expect(assigns(:dossiers)).to include(own_dossier)
        expect(assigns(:dossiers)).not_to include(other_user_dossier)
      end

      it 'does not return another user dossier when searching by its id' do
        get :index, params: { search: other_user_dossier.id.to_s }
        expect(assigns(:dossiers)).not_to include(other_user_dossier)
      end
    end

    context '#procedures_for_select' do
      let(:procedure_a) { create(:procedure, libelle: 'Alpha') }
      let(:procedure_b) { create(:procedure, libelle: 'Bêta') }
      let(:procedure_c) { create(:procedure, libelle: 'Gamma') }

      it 'returns procedures from user dossiers and invitations sorted by libelle' do
        create_list(:dossier, 6, :en_construction, user: user, procedure: procedure_a)
        invited_dossier = create(:dossier, :en_construction, procedure: procedure_b)
        create(:invite, dossier: invited_dossier, user: user)
        create(:dossier, :en_construction, procedure: procedure_c)

        get :index

        expect(assigns(:procedures_for_select)).to eq([['Alpha', procedure_a.id], ['Bêta', procedure_b.id]])
      end

      it 'excludes procedures from invited dossiers hidden by the user' do
        create_list(:dossier, 6, :en_construction, user: user, procedure: procedure_a)
        hidden_invited = create(:dossier, :en_construction, procedure: procedure_b, hidden_by_user_at: Time.current)
        create(:invite, dossier: hidden_invited, user: user)

        get :index

        expect(assigns(:procedures_for_select)).to eq([['Alpha', procedure_a.id]])
      end

      it 'is empty in simple list mode (no filters shown)' do
        create(:dossier, :en_construction, user: user, procedure: procedure_a)

        get :index

        expect(assigns(:show_simple_list)).to be(true)
        expect(assigns(:procedures_for_select)).to eq([])
      end
    end
  end

  describe '#show' do
    before do
      sign_in(user)
    end

    context 'with default output' do
      subject! { get(:show, params: { id: dossier.id }) }

      context 'when the dossier is a brouillon' do
        let(:dossier) { dossiers.brouillon }
        it { is_expected.to redirect_to(brouillon_dossier_path(dossier)) }
      end

      context 'when the dossier has been submitted' do
        let(:dossier) { dossiers.en_construction }
        it do
          expect(assigns(:dossier)).to eq(dossier)
          is_expected.to render_template(:show)
        end
      end
    end

    context "with PDF output" do
      let(:procedure) { create(:procedure) }
      let(:dossier) do
        create(:dossier,
          :accepte,
          :with_populated_champs,
          :with_motivation,
          :with_commentaires,
          procedure: procedure,
          user: user)
      end

      subject! { get(:show, params: { id: dossier.id, format: :pdf }) }

      context 'when the dossier is a brouillon' do
        let(:dossier) { dossiers.brouillon }
        it { is_expected.to redirect_to(brouillon_dossier_path(dossier)) }
      end

      context 'when the dossier has been submitted' do
        it do
          expect(assigns(:acls)).to eq(PiecesJustificativesService.new(user_profile: user, export_template: nil).acl_for_dossier_export(dossier.procedure))
          expect(response).to render_template('dossiers/show')
        end
      end
    end
  end

  describe '#formulaire' do
    let(:dossier) { dossiers.en_construction }

    before do
      sign_in(user)
    end

    subject! { get(:demande, params: { id: dossier.id }) }

    it do
      expect(assigns(:dossier)).to eq(dossier)
      is_expected.to render_template(:demande)
    end
  end

  describe "#create_commentaire" do
    let(:instructeur_with_instant_message) { create(:instructeur) }
    let(:instructeur_without_instant_message) { create(:instructeur) }
    let(:procedure) { procedures.individual }
    # fresh dossier (not the seeded one): saved_commentaire below picks the first commentaire
    let(:dossier) { create(:dossier, :en_construction, procedure: procedure, user: user) }
    let(:saved_commentaire) { dossier.commentaires.first }
    let(:body) { "avant\napres" }
    let(:file) { fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf') }
    let(:scan_result) { true }
    let(:now) { Time.zone.parse("18/09/1981") }

    subject {
      post :create_commentaire, params: {
        id: dossier.id,
        commentaire: {
          body: body,
          piece_jointe: file,
        },
      }
    }

    before do
      travel_to(now)
      sign_in(user)
      allow(ClamavService).to receive(:safe_file?).and_return(scan_result)
      allow(DossierMailer).to receive(:notify_new_commentaire_to_instructeur).and_return(double(deliver_later: nil))
      instructeur_with_instant_message.follow(dossier)
      instructeur_without_instant_message.follow(dossier)
      create(:instructeurs_procedure, instructeur: instructeur_with_instant_message, procedure: procedure, instant_email_new_message: true)
      create(:instructeurs_procedure, instructeur: instructeur_without_instant_message, procedure: procedure, instant_email_new_message: false)
      another_procedure = create(:procedure, instructeurs: [instructeur_without_instant_message])
      instructeur_without_instant_message.follow(create(:dossier, :en_construction, user: user, procedure: another_procedure))
      create(:instructeurs_procedure, instructeur: instructeur_without_instant_message, procedure: create(:procedure), instant_email_new_message: true)
    end

    context 'commentaire creation' do
      it "creates a commentaire" do
        expect { subject }.to change(Commentaire, :count).by(1)

        expect(response).to redirect_to(messagerie_dossier_path(dossier))
        expect(DossierMailer).to have_received(:notify_new_commentaire_to_instructeur).with(dossier, instructeur_with_instant_message.email)
        expect(DossierMailer).not_to have_received(:notify_new_commentaire_to_instructeur).with(dossier, instructeur_without_instant_message.email)
        expect(flash.notice).to be_present
        expect(dossier.reload.last_commentaire_updated_at).to eq(now)
      end

      context 'when dossier is marked as waiting for response' do
        let(:instructeur_message) { create(:commentaire, dossier: dossier, instructeur: instructeur_with_instant_message) }
        let!(:pending_response) { create(:dossier_pending_response, dossier: dossier, commentaire: instructeur_message) }
        let!(:notification) { create(:dossier_notification, instructeur: instructeur_with_instant_message, dossier:, notification_type: :attente_reponse) }

        it "marks pending response as responded when user responds" do
          expect {
            subject
          }.to change { pending_response.reload.responded_at }.from(nil)
        end

        it "removes attente_reponse notification when user responds" do
          expect {
            subject
          }.to change { DossierNotification.where(dossier: dossier, notification_type: :attente_reponse).count }.to(0)
        end
      end

      context 'on a brouillon' do
        let(:dossier) { create(:dossier, :brouillon, procedure:, user:, groupe_instructeur: nil) }

        it 'rejects the message' do
          expect { subject }.not_to change(Commentaire, :count)
          expect(response).to have_http_status(:unprocessable_content)
        end
      end
    end

    context 'notify on new message to experts' do
      let(:expert) { create(:expert) }
      let(:experts_procedure) { create(:experts_procedure, expert: expert, procedure: procedure, notify_on_new_message: true) }
      let(:avis) { create(:avis, dossier: dossier, claimant: instructeur_with_instant_message, experts_procedure: experts_procedure) }
      let(:avis2) { create(:avis, dossier: dossier, claimant: instructeur_with_instant_message, experts_procedure: experts_procedure) }

      context 'when notify_on_new_message is true' do
        before do
          allow(AvisMailer).to receive(:notify_new_commentaire_to_expert).and_return(double(deliver_later: nil))
          avis
          avis2
          subject
        end

        it 'sends just one email to the expert linked to several avis on the same dossier' do
          expect(AvisMailer).to have_received(:notify_new_commentaire_to_expert).with(dossier, avis, expert).once
        end
      end

      context 'when notify_on_new_message is false' do
        let(:experts_procedure) { create(:experts_procedure, expert: expert, procedure: procedure, notify_on_new_message: false) }

        before do
          allow(AvisMailer).to receive(:notify_new_commentaire_to_expert).and_return(double(deliver_later: nil))
          avis
          avis2
          subject
        end

        it 'does not send any email to the expert' do
          expect(AvisMailer).not_to have_received(:notify_new_commentaire_to_expert)
        end
      end
    end

    context "when there are instructeurs who want a badge notification :message" do
      let!(:instructeur_without_message_badge) { create(:instructeur) }
      let!(:groupe_instructeur) { create(:groupe_instructeur, instructeurs: [instructeur_with_instant_message, instructeur_without_instant_message, instructeur_without_message_badge]) }

      before do
        dossier.update(groupe_instructeur:)
      end

      it "create message notification only for instructeur follower" do
        expect { subject }.to change(DossierNotification, :count).by(2)

        notifications = DossierNotification.where(
          dossier_id: dossier.id,
          notification_type: :message
        )

        expect(notifications.pluck(:instructeur_id)).to match_array([
          instructeur_with_instant_message.id,
          instructeur_without_instant_message.id,
        ])
      end
    end
  end

  describe '#notify_owner_for_changes' do
    let(:owner) { create(:user) }
    let(:invite) { create(:user) }
    let(:dossier) { create(:dossier, user: owner) }

    let(:mailer_double) { double(deliver_later: true) }

    subject do
      post :notify_owner_for_changes, params: { id: dossier.id }
    end

    before do
      sign_in(invite)

      create(:invite, dossier: dossier, user: invite)
      allow(DossierMailer)
        .to receive(:notify_owner_for_changes)
        .and_return(mailer_double)
    end

    it 'send an email to the owner with 30 min delay and redirects to brouillon' do
      subject

      expect(DossierMailer).to have_received(:notify_owner_for_changes)
        .with(dossier, invite)

      expect(mailer_double).to have_received(:deliver_later)
        .with(wait: 30.minutes)

      expect(flash.notice).to be_present
      expect(response).to redirect_to(brouillon_dossier_path(dossier))
    end

    context 'when dossier is en construction' do
      before do
        dossier.update!(state: :en_construction)
      end
      it 'redirects to modifier' do
        subject
        expect(response).to redirect_to(modifier_dossier_path(dossier))
      end
    end
  end

  describe "#attestation_depot" do
    before { sign_in(user) }

    subject do
      get :attestation_depot, format: :pdf, params: { id: dossier.id }
    end

    context 'when the dossier has been submitted' do
      let(:dossier) { dossiers.en_construction }

      before do
        allow(WeasyprintService).to receive(:generate_pdf).and_return("%PDF-1.4 fake")
      end

      it 'sends a PDF document' do
        subject
        expect(response.headers['Content-Type']).to include('application/pdf')
      end

      it 'calls WeasyPrint with the correct context' do
        subject
        expect(WeasyprintService).to have_received(:generate_pdf)
          .with(a_string_matching(/#{dossier.procedure.libelle}/), { procedure_id: dossier.procedure.id, dossier_id: dossier.id })
      end

      it 'includes dossier identity in the HTML' do
        subject
        expect(WeasyprintService).to have_received(:generate_pdf)
          .with(a_string_matching(/#{dossier.individual.prenom}/), anything)
      end
    end

    context 'when the dossier is still a draft' do
      let(:dossier) { dossiers.brouillon }

      it 'raises an error' do
        expect { subject }.to raise_error(ActionController::BadRequest)
      end
    end
  end

  describe '#destroy' do
    before { sign_in(user) }

    subject { delete :destroy, params: { id: dossier.id } }

    shared_examples_for "the dossier can not be deleted" do
      it "doesn’t notify the deletion" do
        expect(DossierMailer).not_to receive(:notify_en_construction_deletion_to_administration)
        subject
      end

      it "doesn’t delete the dossier" do
        subject
        expect(Dossier.find_by(id: dossier.id)).not_to eq(nil)
        expect(dossier.procedure.deleted_dossiers.count).to eq(0)
      end
    end

    context 'when dossier is owned by signed in user' do
      let(:procedure) { create(:procedure) }
      let(:dossier) { create(:dossier, :en_construction, groupe_instructeur:, user:, autorisation_donnees: true) }
      let(:groupe_instructeur) { create(:groupe_instructeur, procedure:, instructeurs: [instructeur]) }
      let(:instructeur) { create(:instructeur) }

      before do
        instructeur.followed_dossiers << dossier
      end

      it "notifies the instructeur of the deletion" do
        expect(DossierMailer).to receive(:notify_en_construction_deletion_to_administration).with(kind_of(Dossier), instructeur.email).and_return(double(deliver_later: nil))
        subject
      end

      it "hide the dossier and does not create a deleted dossier" do
        procedure = dossier.procedure
        dossier_id = dossier.id
        subject
        expect(Dossier.find_by(id: dossier_id)).to be_present
        expect(Dossier.find_by(id: dossier_id).hidden_by_user_at).to be_present
        expect(procedure.deleted_dossiers.count).to eq(0)
      end

      it "fill hidden by reason" do
        subject
        expect(dossier.reload.hidden_by_reason).not_to eq(nil)
        expect(dossier.reload.hidden_by_reason).to eq("user_request")
      end

      it { is_expected.to redirect_to(dossiers_path) }

      context "and the instruction has started" do
        let(:dossier) { dossiers.en_instruction }

        it_behaves_like "the dossier can not be deleted"
        it { is_expected.to redirect_to(dossiers_path) }
      end
    end

    context 'when dossier is not owned by signed in user' do
      let(:user2) { create(:user) }
      let(:dossier) { create(:dossier, user: user2, autorisation_donnees: true, procedure: procedures.individual) }

      it_behaves_like "the dossier can not be deleted"
      it { is_expected.to redirect_to(root_path) }

      context 'but user is invited' do
        before { dossier.invites.create(user:, email: user.email, message: 'Salut', email_sender: user2.email) }

        it do
          procedure = dossier.procedure
          dossier_id = dossier.id

          expect(user.invite?(dossier)).to be_truthy
          is_expected.to redirect_to(dossiers_path)
          expect(Dossier.find_by(id: dossier_id)).to be_present
          expect(Dossier.find_by(id: dossier_id).hidden_by_user_at).to be_nil
          expect(procedure.deleted_dossiers.count).to eq(0)
          expect(user.invite?(dossier)).to be_falsy
        end
      end
    end
  end

  describe '#set_accuse_lecture_agreement_at' do
    let(:dossier) { dossiers.en_instruction }

    before { sign_in(user) }

    it 'updates accuse_lecture_agreement_at' do
      expect { post :set_accuse_lecture_agreement_at, params: { id: dossier.id } }
        .to change { dossier.reload.accuse_lecture_agreement_at }.from(nil)
    end
  end

  describe '#rendez_vous' do
    render_views

    let(:dossier) { dossiers.en_instruction }

    before { sign_in(user) }

    subject { get :rendez_vous, params: { id: dossier.id } }

    context 'without a booked rdv' do
      it { is_expected.to redirect_to(dossier_path(dossier)) }
    end

    context 'with a booked rdv' do
      let!(:rdv) { create(:rdv, :booked, dossier:, instructeur: instructeurs.default) }

      it 'links to the rdv on RDV Service Public' do
        expect(subject).to have_http_status(:ok)
        expect(response.body).to include(RdvService.rdv_sp_rdv_user_url(rdv.rdv_external_id))
      end
    end
  end

  describe '#restore' do
    before { sign_in(user) }
    subject { patch :restore, params: { id: dossier.id } }

    context 'when the user want to restore his dossier' do
      let!(:dossier) { create(:dossier, :accepte, :with_individual, en_construction_at: Time.zone.yesterday.beginning_of_day.utc, hidden_by_user_at: Time.zone.yesterday.beginning_of_day.utc, user: user, autorisation_donnees: true, procedure: procedures.individual) }

      before { subject }

      it 'must have hidden_by_user_at nil' do
        expect(dossier.reload.hidden_by_user_at).to be_nil
      end
    end
  end

  describe '#new' do
    let(:procedure) { procedures.entreprise }
    let(:procedure_id) { procedure.id }
    let(:params) { { procedure_id: procedure_id } }

    subject { get :new, params: params }

    it 'clears the stored procedure context' do
      subject
      expect(controller.stored_location_for(:user)).to be nil
    end

    context 'when params procedure_id is present' do
      context 'when procedure_id is valid' do
        context 'when user is logged in' do
          before do
            sign_in user
            allow(Ami::CreateNotificationService).to receive(:call)
          end

          it { is_expected.to have_http_status(302) }
          it { expect { subject }.to change(Dossier, :count).by 1 }
          context 'when procedure is for entreprise' do
            it { is_expected.to redirect_to siret_dossier_path(id: Dossier.last) }
          end

          context 'when procedure is for particulier' do
            let(:procedure) { procedures.individual }
            it { is_expected.to redirect_to identite_dossier_path(id: Dossier.last) }
          end

          it 'enqueues AMI notification for created draft' do
            subject

            expect(Ami::CreateNotificationService).to have_received(:call).with(dossier: Dossier.last)
          end

          context 'when procedure is closed' do
            let(:procedure) { create(:procedure, :closed) }

            it { is_expected.to redirect_to dossiers_path }
          end
        end
        context 'when user is not logged' do
          it do
            is_expected.to have_http_status(302)
            is_expected.to redirect_to new_user_session_path
          end
        end
      end

      context 'when procedure_id is not valid' do
        let(:procedure_id) { 0 }

        before do
          sign_in user
        end

        it { is_expected.to redirect_to dossiers_path }
      end

      context 'when procedure is not published' do
        let(:procedure) { create(:procedure) }

        before do
          sign_in user
        end

        it { is_expected.to redirect_to dossiers_path }

        context 'and brouillon param is passed' do
          subject { get :new, params: { procedure_id: procedure_id, brouillon: true } }

          it do
            is_expected.to have_http_status(302)
            is_expected.to redirect_to siret_dossier_path(id: Dossier.last)
          end
        end
      end
    end
  end

  describe "#dossier_for_help" do
    before do
      sign_in(user)
      controller.params[:dossier_id] = dossier_id.to_s
    end

    subject { controller.dossier_for_help }

    context 'when the id matches a dossier owned by the current user' do
      let(:dossier) { dossiers.brouillon }
      let(:dossier_id) { dossier.id }

      it { is_expected.to eq dossier }
    end

    context 'when the id matches a dossier the current user was invited to' do
      let(:dossier) { create(:dossier) }
      let(:dossier_id) { dossier.id }
      before { create(:invite, dossier:, user:) }

      it { is_expected.to eq dossier }
    end

    context 'when the id matches a dossier from another user' do
      let(:other_user) { create(:user) }
      let(:other_dossier) { create(:dossier, user: other_user) }
      let(:dossier_id) { other_dossier.id }

      it { is_expected.to be nil }
    end

    context 'when the id doesn’t match an existing dossier' do
      let(:dossier_id) { 9999999 }
      it { is_expected.to be nil }
    end

    context 'when the id is empty' do
      let(:dossier_id) { nil }
      it { is_expected.to be nil }
    end
  end

  describe '#extend_conservation' do
    let(:procedure) { procedures.individual }
    let(:dossier) { dossiers.brouillon }
    subject { post :extend_conservation, params: { dossier_id: dossier.id } }
    context 'when user logged in' do
      before { sign_in(user) }
      it 'works' do
        expect(subject).to redirect_to(dossier_path(dossier))
      end

      it 'extends conservation_extension by duree_conservation_dossiers_dans_ds' do
        subject
        expect(dossier.reload.conservation_extension).to eq(procedure.duree_conservation_dossiers_dans_ds.months)
      end

      it 'updates expired_at' do
        # (Nov 30 + 3 months) + 3 months is May 28: extending is from the reference date, not the old expired_at
        travel_to(Time.zone.local(2025, 11, 30, 12))
        subject
        expect(dossier.reload.expired_at).to eq(Time.zone.local(2026, 5, 30, 12))
      end

      it 'flashed notice success' do
        subject
        expect(flash[:notice]).to eq(I18n.t('views.users.dossiers.archived_dossier', duree_conservation_dossiers_dans_ds: procedure.duree_conservation_dossiers_dans_ds))
      end

      [:en_construction, :en_instruction, :accepte, :refuse].each do |state|
        context "when the dossier is #{state}" do
          let(:dossier) { dossiers.public_send(state) }

          it 'leaves the conservation untouched and alerts' do
            expect { subject }.not_to change { dossier.reload.attributes.values_at('conservation_extension', 'expired_at') }
            expect(response).to redirect_to(dossier_path(dossier))
            expect(flash[:alert]).to eq(I18n.t('users.dossiers.conservation_cannot_be_extended'))
          end
        end
      end

      context 'when the dossier belongs to someone else' do
        let(:user) { users.instructeur }
        let(:dossier) { dossiers.accepte }

        it 'is forbidden without the conservation alert' do
          expect { subject }.not_to change { dossier.reload.conservation_extension }
          expect(response).to redirect_to(root_path)
          expect(flash[:alert]).to eq(I18n.t('users.dossiers.no_access_html', email: user.email))
        end
      end
    end

    context 'when not logged in' do
      it { is_expected.to redirect_to(new_user_session_path) }
    end
  end

  describe '#extend_conservation_and_restore' do
    let(:procedure) { procedures.individual }
    subject { post :extend_conservation_and_restore, params: { dossier_id: dossier.id } }

    before do
      dossier.update!(hidden_by_expired_at: 1.day.ago, hidden_by_reason: :expired)
      sign_in(user)
    end

    context 'when the dossier is a brouillon hidden by expiration' do
      let(:dossier) { dossiers.brouillon }

      it 'restores it and extends its conservation' do
        subject
        dossier.reload
        expect(dossier.hidden_by_expired_at).to be_nil
        expect(dossier.conservation_extension).to eq(procedure.duree_conservation_dossiers_dans_ds.months)
      end
    end

    context 'when the dossier is accepte and hidden by expiration' do
      let(:dossier) { dossiers.accepte }

      it 'keeps it hidden, leaves the conservation untouched and redirects to the trash' do
        expect { subject }.not_to change { dossier.reload.conservation_extension }
        expect(dossier.hidden_by_expired_at).to be_present
        expect(response).to redirect_to(trash_path)
        expect(flash[:alert]).to eq(I18n.t('users.dossiers.conservation_cannot_be_extended'))
      end
    end
  end

  describe '#clone' do
    let(:dossier) { create(:dossier, procedure: procedure) }
    subject { post :clone, params: { id: dossier.id } }

    context 'not signed in' do
      let(:procedure) { create(:procedure) }

      it { expect(subject).to redirect_to(new_user_session_path) }
    end

    context 'signed with user dossier' do
      let(:procedure) { create(:procedure, :with_all_champs) }

      before do
        sign_in dossier.user
        allow(Ami::CreateNotificationService).to receive(:call)
      end

      it { expect(subject).to redirect_to(brouillon_dossier_path(Dossier.last)) }
      it { expect { subject }.to change { dossier.user.dossiers.count }.by(1) }

      it 'enqueues AMI notification' do
        subject

        expect(Ami::CreateNotificationService).to have_received(:call).with(dossier: Dossier.last)
      end
    end
  end

  describe '#show' do
    let(:dossier) { create(:dossier, :en_construction, user: user) }

    before { sign_in(user) }

    context 'when dossier is in trash' do
      before { dossier.hide_and_keep_track!(user, :user_request) }

      it 'redirects to trash page' do
        get :show, params: { id: dossier.id }
        expect(response).to redirect_to(corbeille_dossier_path(dossier.id))
      end
    end

    context 'when dossier is deleted' do
      before do
        dossier.destroy
        create(:deleted_dossier, dossier_id: dossier.id, user_id: user.id)
      end

      it 'redirects to deleted page' do
        get :show, params: { id: dossier.id }
        expect(response).to redirect_to(supprime_dossier_path(dossier.id))
      end
    end

    context 'when dossier not found' do
      it 'raises not found' do
        expect { get :show, params: { id: 42 } }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end
  end

  describe 'pro_connect_restriction' do
    let(:user) { create(:user) }
    let(:procedure) { create(:procedure, :for_individual, :published, pro_connect_restriction: :all) }
    let(:brouillon) { create(:dossier, :brouillon, :with_individual, user:, procedure:) }

    before { sign_in user }

    context 'when user is ProConnected' do
      before { sign_in(user, login_method: :pro_connect) }

      it 'allows creating a dossier' do
        post :new, params: { procedure_id: procedure.id }
        expect(response).to redirect_to(identite_dossier_path(Dossier.last))
      end

      it 'allows submitting' do
        post :submit_brouillon, params: { id: brouillon.id, dossier: {} }
        brouillon.reload
        expect(brouillon).to be_en_construction
      end
    end

    context 'when user is not ProConnected' do
      it 'does not allow create new dossier and redirects to pro_connect_required' do
        expect { post :new, params: { procedure_id: procedure.id } }.not_to change { Dossier.count }
        expect(response).to redirect_to(pro_connect_required_path)
        expect(flash[:alert]).to include("ProConnect")
      end

      it 'redirects to pro_connect_required' do
        post :submit_brouillon, params: { id: brouillon.id, dossier: {} }
        expect(response).to redirect_to(pro_connect_required_path)
        expect(flash[:alert]).to include("ProConnect")
        brouillon.reload
        expect(brouillon).to be_brouillon
      end
    end

    context 'when restriction is admin only and user is not ProConnected' do
      let(:procedure) { create(:procedure, :for_individual, :published, pro_connect_restriction: :instructeurs) }
      it 'allows creating a dossier' do
        post :new, params: { procedure_id: procedure.id }
        expect(response).to redirect_to(identite_dossier_path(Dossier.last))
      end
    end
  end

  describe 'France Connect+ restriction' do
    let(:user) { create(:user) }
    let(:procedure) { create(:procedure, :for_individual, :published, france_connect_plus_required: true) }
    let(:dossier) { create(:dossier, :en_construction, :with_individual, user:, procedure:) }

    before { allow(FranceConnectPlusService).to receive(:enabled?).and_return(true) }

    context 'when the user signed in another way' do
      before { sign_in(user, login_method: :password) }

      it 'sends them to sign in with FranceConnect+, then back to the dossier' do
        get :show, params: { id: dossier.id }

        expect(response).to redirect_to(france_connect_plus_required_path)
        expect(flash[:alert]).to include('FranceConnect+')
        expect(controller.stored_location_for(:user)).to eq(dossier_path(dossier))
      end

      it 'keeps every page of the dossier from them' do
        get :messagerie, params: { id: dossier.id }
        expect(response).to redirect_to(france_connect_plus_required_path)

        get :demande, params: { id: dossier.id }
        expect(response).to redirect_to(france_connect_plus_required_path)
      end

      it 'does not create a dossier' do
        expect { post :new, params: { procedure_id: procedure.id } }.not_to change { Dossier.count }
        expect(response).to redirect_to(france_connect_plus_required_path)
      end

      it 'does not create a dossier on the draft revision of the published procedure either' do
        expect { post :new, params: { procedure_id: procedure.id, brouillon: true } }.not_to change { Dossier.count }
        expect(response).to redirect_to(france_connect_plus_required_path)
      end

      it 'creates a test dossier on a procedure not published yet' do
        draft_procedure = create(:procedure, :for_individual, france_connect_plus_required: true)

        expect { post :new, params: { procedure_id: draft_procedure.id, brouillon: true } }.to change { Dossier.count }.by(1)
        expect(user.dossiers.last.revision).to eq(draft_procedure.draft_revision)
      end

      it 'still lists the dossiers' do
        get :index
        expect(response).to have_http_status(:ok)
      end
    end

    context 'when the user signed in another way saves a field' do
      let(:dossier) { create(:dossier, :brouillon, :with_individual, user:, procedure:) }

      before { sign_in(user, login_method: :password) }

      it 'comes back to the dossier, not to the saving request' do
        patch :update, params: { id: dossier.id, dossier: { champs_public_attributes: {} } }

        expect(response).to redirect_to(france_connect_plus_required_path)
        expect(controller.stored_location_for(:user)).to eq(dossier_path(dossier))
      end
    end

    context 'when an administrateur previews the procedure' do
      let(:procedure) { create(:procedure, :for_individual, :published, france_connect_plus_required: true, public_type_de_champs: [{ type: :text }]) }
      let(:dossier) { create(:dossier, :brouillon, :with_individual, user:, procedure:, for_procedure_preview: true) }

      before { sign_in(user, login_method: :password) }

      it 'lets them fill the preview' do
        champ = dossier.public_root_champs.first
        patch :update, params: { id: dossier.id, dossier: { champs_public_attributes: { champ.public_id => { value: 'aperçu' } } } }, format: :turbo_stream
        expect(response).to have_http_status(:ok)
      end
    end

    context 'when an invite signed in another way' do
      let(:invited_user) { create(:user) }

      before do
        create(:invite, dossier:, user: invited_user)
        sign_in(invited_user, login_method: :france_connect)
      end

      it 'sends them to sign in with FranceConnect+' do
        get :show, params: { id: dossier.id }
        expect(response).to redirect_to(france_connect_plus_required_path)
      end
    end

    context 'when the user signed in with FranceConnect+' do
      before { sign_in(user, login_method: :france_connect_plus) }

      it 'shows the dossier' do
        get :show, params: { id: dossier.id }
        expect(response).to have_http_status(:ok)
      end
    end

    context 'when another FranceConnect+ identity linked to the account signs in' do
      let(:dossier) { create(:dossier, :en_construction, :with_individual, user:, procedure:, france_connect_plus_sub: 'owner_sub') }

      before do
        another_identity = create(:france_connect_information, user:, france_connect_particulier_id: 'another_sub')
        sign_in(user, login_method: :france_connect_plus, france_connect_information: another_identity)
      end

      it 'keeps the dossier closed, saying it is bound to another identity' do
        get :show, params: { id: dossier.id }
        expect(response).to redirect_to(france_connect_plus_required_path)
        expect(flash[:alert]).to include('lié à une autre identité FranceConnect+')
      end
    end

    context 'when the owner opens an unbound dossier with FranceConnect+' do
      before do
        identity = create(:france_connect_information, user:, france_connect_particulier_id: 'owner_sub')
        sign_in(user, login_method: :france_connect_plus, france_connect_information: identity)
      end

      it 'binds it to their identity' do
        get :show, params: { id: dossier.id }

        expect(response).to have_http_status(:ok)
        expect(dossier.reload.france_connect_plus_sub).to eq('owner_sub')
      end
    end

    context 'when the dossiers list shows chosen champ values' do
      render_views

      let(:procedure) { create(:procedure, :for_individual, :published, france_connect_plus_required: true, public_type_de_champs: [{ type: :text, libelle: 'Titre' }]) }
      let(:column) { procedure.customizable_columns.first }

      before do
        create(:dossiers_list_personnalisation, user:, procedure:, displayed_columns: [column])
        dossier.champs.find { _1.stable_id == column.stable_id }.update!(value: 'Valeur du dossier')
      end

      it 'hides them from a session opened another way' do
        sign_in(user, login_method: :password)

        get :index

        expect(response.body).not_to include('Valeur du dossier')
        expect(response.body).to include('Connectez-vous avec FranceConnect+ pour voir le détail de ce dossier.')
      end

      it 'shows them to a FranceConnect+ session' do
        sign_in(user, login_method: :france_connect_plus)

        get :index

        expect(response.body).to include('Valeur du dossier')
      end
    end

    context 'when FranceConnect+ is switched off' do
      before do
        allow(FranceConnectPlusService).to receive(:enabled?).and_return(false)
        sign_in(user, login_method: :password)
      end

      it 'keeps the dossier closed' do
        get :show, params: { id: dossier.id }
        expect(response).to redirect_to(france_connect_plus_required_path)
      end
    end
  end

  describe 'GET #transfer_requests' do
    let(:user) { create(:user, email: 'destinataire@example.com') }
    before { sign_in(user) }

    let(:expediteur) { create(:user) }

    it 'assigns dossiers transferred to user email' do
      dossier = create(:dossier, :en_construction, user: expediteur)
      transfer = DossierTransfer.create(email: 'destinataire@example.com', dossiers: [dossier])
      dossier.update!(dossier_transfer_id: transfer.id)

      get :transfer_requests
      expect(assigns(:pending_transfers)).to include(dossier)
    end

    it 'excludes dossiers transferred to other emails' do
      other_dossier = create(:dossier, :en_construction, user: expediteur)
      transfer = DossierTransfer.create(email: 'autre@example.com', dossiers: [other_dossier])
      other_dossier.update!(dossier_transfer_id: transfer.id)

      get :transfer_requests
      expect(assigns(:pending_transfers)).not_to include(other_dossier)
    end

    it 'is accessible without ownership restriction' do
      get :transfer_requests
      expect(response).to have_http_status(:ok)
    end
  end

  describe 'GET #trash' do
    let(:user) { create(:user) }
    before { sign_in(user) }

    it 'assigns dossiers hidden by user or expired' do
      hidden_by_user = create(:dossier, :en_construction, user: user, hidden_by_user_at: Time.current)
      hidden_by_expired = create(:dossier, :en_construction, user: user, hidden_by_expired_at: Time.current)
      visible = create(:dossier, :en_construction, user: user)

      get :trash

      expect(assigns(:dossiers)).to include(hidden_by_user, hidden_by_expired)
      expect(assigns(:dossiers)).not_to include(visible)
    end

    it 'paginates dossiers' do
      create_list(:dossier, 30, :en_construction, user: user, hidden_by_user_at: Time.current)
      get :trash
      expect(assigns(:dossiers).size).to eq(25)
    end

    it 'is accessible without ownership restriction' do
      get :trash
      expect(response).to have_http_status(:ok)
    end
  end

  describe '#accept_suggestion' do
    include Logic
    render_views

    before_all { seed "cases/champ_suggestions" }

    let(:source_dossier) { dossiers.suggestions_source }
    let(:dossier) { dossiers.suggestions_brouillon }
    let(:type_de_champ) { dossier.revision.public_root_type_de_champs.find { it.type_champ == 'text' } }
    let(:champ) { dossier.public_root_champs.find { it.stable_id == type_de_champ.stable_id } }
    let(:flagged_procedures) { [procedures.suggestions_source, procedures.suggestions_target] }
    let(:signed_in_user) { user }

    def suggest(value, target: dossier, **attributes)
      create(:champ_suggestion, dossier: target, source_dossier:, stable_id: type_de_champ.stable_id, value:, **attributes)
    end

    let!(:suggestion) { suggest('Marlène') }

    before do
      enable_champ_matching(*flagged_procedures)
      sign_in(signed_in_user)
    end

    after { flagged_procedures.each { Flipper.disable(:champ_matching, ProcedureFlipperActor.new(it.id)) } }

    # validate: what the button sends, like an autosave
    subject { patch :accept_suggestion, params: { id: dossier.id, public_id: champ.public_id, suggestion_id: suggestion.id, validate: 'true' }, format: :turbo_stream }

    it 'fills the champ, marks the suggestion accepted and announces it' do
      subject

      expect(response).to have_http_status(:success)
      expect(response.media_type).to eq('text/vnd.turbo-stream.html')
      expect(champ.reload.value).to eq('Marlène')
      expect(suggestion.reload).to be_accepted
      expect(response.body).to include("#{champ.focusable_input_id}-aria-live", I18n.t('users.dossiers.accept_suggestion.filled', value: 'Marlène'))
      # the value the usager may have typed must not survive the morph
      expect(Nokogiri::HTML.fragment(response.body).at_css("##{champ.focusable_input_id}")['data-turbo-force']).to eq('server')
      expect(response.body).to include(%(<turbo-stream action="focus" target="#{champ.focusable_input_id}">))
    end

    context 'when the dossier can no longer be updated' do
      before { dossier.update_columns(state: Dossier.states.fetch(:en_instruction)) }

      it 'redirects to the dossier, as an update does' do
        subject

        expect(response).to redirect_to(dossier_path(dossier))
        expect(champ.reload.value).to be_blank
      end
    end

    it 'empties the live region before the message, so the same value accepted again is announced again' do
      subject

      updates = Nokogiri::HTML.fragment(response.body).css("turbo-stream[action='update'][target='#{champ.focusable_input_id}-aria-live']")
      expect(updates.map { [it['delay'], it.at_css('template').inner_html.strip] }).to eq([[nil, ''], ['100', I18n.t('users.dossiers.accept_suggestion.filled', value: 'Marlène')]])
    end

    context 'with a value carrying markup' do
      let!(:suggestion) { suggest('<img src=x onerror=alert(1)>') }

      it 'announces it as text' do
        subject

        expect(response.body).not_to include('<img src=x')
        expect(response.body).to include('&lt;img src=x onerror=alert(1)&gt;')
      end
    end

    it 'refreshes the ineligibility alert, like a typed value' do
      dossier.revision.update!(ineligibilite_enabled: true, ineligibilite_message: 'Inéligible', ineligibilite_rules: ds_eq(champ_value(type_de_champ.stable_id), constant('Marlène')))

      subject

      expect(response.body).to include('target="ineligibilite_rules_modal"')
    end

    it 'announces a value that could not be saved, and leaves the champ as it was' do
      allow_any_instance_of(Champs::TextChamp).to receive(:save).and_return(false)

      subject

      expect(response.body).to include(I18n.t('users.dossiers.accept_suggestion.not_filled'), %(<turbo-stream action="focus" target="#{champ.focusable_input_id}">))
      expect(Nokogiri::HTML.fragment(response.body).at_css("##{champ.focusable_input_id}")['value']).to be_blank
      expect(suggestion.reload).not_to be_accepted
    end

    it 'keeps the suggestion zone displayed and lets another value replace the first' do
      other = suggest('Marlène bis', position: 2)

      subject
      patch :accept_suggestion, params: { id: dossier.id, public_id: champ.public_id, suggestion_id: other.id }, format: :turbo_stream

      expect(champ.reload.value).to eq('Marlène bis')
      expect(suggestion.reload).not_to be_accepted
      expect(other.reload).to be_accepted
      expect(dossier.reload.champ_suggestions_for(type_de_champ)).to contain_exactly(suggestion, other)
    end

    # No suggestible type (text, date, email, phone) can drive a condition: a checkbox stands in
    # for the champ the condition reads, to check the response carries the conditional champs.
    context 'when the dossier has a conditional champ' do
      let(:procedure) do
        create(:procedure, :published, public_type_de_champs: [
          { type: :text, libelle: 'Prénom', stable_id: 701 },
          { type: :checkbox, libelle: 'Case', stable_id: 703 },
          { type: :text, libelle: 'Conditionné', stable_id: 702, condition: ds_eq(champ_value(703), constant(true)) },
        ])
      end
      let(:dossier) { create(:dossier, :brouillon, user:, procedure:, autorisation_donnees: true) }
      let(:type_de_champ) { dossier.revision.public_root_type_de_champs.find { it.stable_id == 701 } }
      let(:flagged_procedures) { [procedure, procedures.suggestions_source] }

      before { dossier.public_root_champs.find { it.stable_id == 703 }.update!(value: 'true') }

      it 'streams the conditional champ to show' do
        subject

        conditional = dossier.reload.public_root_champs.find { it.stable_id == 702 }
        expect(response.body).to include('action="show"', conditional.input_group_id)
      end
    end

    context 'when an invited user asks' do
      let(:signed_in_user) { create(:user) }

      before { create(:invite, dossier:, user: signed_in_user) }

      it 'is refused and does not fill the champ' do
        subject

        expect(response).to redirect_to(root_path)
        expect(champ.reload.value).to be_blank
        expect(suggestion.reload).not_to be_accepted
      end
    end

    context 'when the dossier is not a brouillon' do
      before { dossier.update_columns(state: Dossier.states.fetch(:en_construction)) }

      it 'renders the champ again without filling it' do
        expect(subject).to have_http_status(:success)
        expect(champ.reload.value).to be_blank
        expect(response.body).to include(I18n.t('users.dossiers.accept_suggestion.not_filled'))
      end
    end

    context 'when the dossier became for someone else' do
      before { dossier.update_columns(for_tiers: true) }

      it 'renders the champ again without filling it' do
        expect(subject).to have_http_status(:success)
        expect(champ.reload.value).to be_blank
        expect(response.body).to include(I18n.t('users.dossiers.accept_suggestion.not_filled'))
      end
    end

    context 'when the procedure requires ProConnect' do
      before { dossier.procedure.update!(pro_connect_restriction: :all) }

      it 'does not fill the champ' do
        expect(subject).to redirect_to(pro_connect_required_path)
        expect(champ.reload.value).to be_blank
      end
    end

    context 'when the flag is off on the dossier procedure' do
      let(:flagged_procedures) { [procedures.suggestions_source] }

      it 'renders the champ again without filling it' do
        expect(subject).to have_http_status(:success)
        expect(champ.reload.value).to be_blank
        expect(response.body).to include(I18n.t('users.dossiers.accept_suggestion.not_filled'))
      end
    end

    # What makes a suggestion offered is specified on Dossier#champ_suggestions_for.
    context 'when the suggestion is not offered on this dossier' do
      let(:other_dossier) { create(:dossier, :brouillon, user:, procedure: procedures.suggestions_target) }

      let!(:suggestion) { suggest('Autre', target: other_dossier) }

      it 'renders the champ again without filling it' do
        expect(subject).to have_http_status(:success)
        expect(response.body).to include(champ.input_group_id)
        expect(champ.reload.value).to be_blank
        expect(response.body).to include("#{champ.focusable_input_id}-aria-live", I18n.t('users.dossiers.accept_suggestion.not_filled'), %(<turbo-stream action="focus" target="#{champ.focusable_input_id}">))
      end
    end
  end

  describe '#new with champ suggestions' do
    let(:procedure) { procedures.individual }

    before do
      sign_in(user)
      allow(Ami::CreateNotificationService).to receive(:call)
    end

    after { Flipper.disable(:champ_matching, ProcedureFlipperActor.new(procedure.id)) }

    it 'does not enqueue the build without the flag' do
      expect { get :new, params: { procedure_id: procedure.id } }.not_to have_enqueued_job(BuildChampSuggestionsJob)
    end

    it 'enqueues the build with the flag' do
      Flipper.enable(:champ_matching, ProcedureFlipperActor.new(procedure.id))

      expect { get :new, params: { procedure_id: procedure.id } }.to have_enqueued_job(BuildChampSuggestionsJob).with(an_instance_of(Dossier))
    end
  end

  describe '#brouillon building champ suggestions' do
    before_all { seed "cases/champ_suggestions" }

    let(:dossier) { dossiers.suggestions_brouillon }

    before do
      sign_in(user)
      enable_champ_matching(procedures.suggestions_source, procedures.suggestions_target)
    end

    it 'builds the suggestions not built yet, before the render' do
      expect { get :brouillon, params: { id: dossier.id } }.to change { dossier.champ_suggestions.count }.from(0)
    end

    it 'builds nothing without the flag' do
      Flipper.disable(:champ_matching, ProcedureFlipperActor.new(dossier.procedure.id))

      expect { get :brouillon, params: { id: dossier.id } }.not_to change { dossier.champ_suggestions.count }
    end

    it 'shows the page without suggestions when building them fails, and reports it' do
      allow_any_instance_of(Dossier).to receive(:champ_suggestions_to_insert).and_raise(ActiveRecord::StatementInvalid)
      expect(Sentry).to receive(:capture_exception).with(ActiveRecord::StatementInvalid)

      get :brouillon, params: { id: dossier.id }

      expect(response).to have_http_status(:success)
    end
  end

  describe '#update_identite purging champ suggestions' do
    before_all { seed "cases/champ_suggestions" }

    let(:dossier) { dossiers.suggestions_brouillon }
    let(:individual_params) { { gender: 'Mme', nom: 'Dupont', prenom: 'Marlène', birthdate: '1985-03-12' } }

    let!(:suggestion) { create(:champ_suggestion, dossier:, source_dossier: dossiers.suggestions_source) }

    before { sign_in(user) }

    it 'keeps the suggestions of a dossier filled by its owner' do
      patch :update_identite, params: { id: dossier.id, dossier: { for_tiers: 'false', individual_attributes: individual_params } }

      expect(dossier.champ_suggestions).to contain_exactly(suggestion)
    end

    it 'purges them when the dossier becomes for_tiers' do
      patch :update_identite, params: {
        id: dossier.id, dossier: {
          for_tiers: 'true', mandataire_first_name: 'Paul', mandataire_last_name: 'Durand',
        individual_attributes: individual_params.merge(email_notification: 'false', notification_method: 'no_notification'),
        },
      }

      expect(dossier.reload).to be_for_tiers
      expect(dossier.champ_suggestions).to be_empty
    end
  end

  describe '#revert_prefill' do
    before { sign_in(user) }

    let(:procedure) { create(:procedure, :published, public_type_de_champs: [{}]) }
    let(:dossier) { create(:dossier, user:, procedure:) }
    let(:champ) { dossier.public_root_champs.first }

    subject { patch :revert_prefill, params: { id: dossier.id, public_id: champ.public_id }, format: :turbo_stream }

    context 'when champ has prefilled_original_value' do
      before do
        champ.update!(prefilled: true, value: 'modified', prefilled_original_value: { 'value' => 'original' })
      end

      it 'restores the original value and responds with turbo_stream' do
        subject
        expect(champ.reload.value).to eq('original')
        expect(response).to have_http_status(:success)
        expect(response.media_type).to eq('text/vnd.turbo-stream.html')
      end
    end

    context 'when champ has no prefilled_original_value' do
      before { champ.update!(value: 'some_value') }

      it 'does not change the value' do
        subject
        expect(champ.reload.value).to eq('some_value')
        expect(response).to have_http_status(:success)
      end
    end

    context 'when the champ is a child of a repetition' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :repetition, children: [{}] }]) }
      let(:repetition) { dossier.public_root_champs.first.type_de_champ }
      let(:champ) do
        child = dossier.type_de_champ(repetition.stable_id).flat_children.first
        dossier.champ_for_update(child, row_id: dossier.champ(repetition.public_id(nil)).row_ids.first, updated_by: user.email)
      end

      before { champ.update!(prefilled: true, value: 'modified', prefilled_original_value: { 'value' => 'original' }) }

      it 'restores the original value of the child' do
        subject

        expect(champ.reload.value).to eq('original')
      end
    end

    context 'when the champ is the row marker of a prefilled repetition' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :repetition, children: [{}] }]) }
      let(:repetition) { dossier.public_champs.first }
      let(:source) { double(public_id: '100') }
      let!(:row_id) { repetition.add_row(updated_by: user.email, prefilled_by: source) }

      it 'leaves the marker untouched' do
        patch :revert_prefill, params: { id: dossier.id, public_id: repetition.type_de_champ.public_id(row_id) }, format: :turbo_stream

        expect(response).to have_http_status(:success)
        expect(Dossier.find(dossier.id).public_champs.first.rows.find { it.id == row_id }.prefilled_by).to eq(source.public_id)
      end
    end

    context 'when dossier is en_construction (buffer stream)' do
      let(:dossier) { create(:dossier, :en_construction, user:, procedure:) }

      before do
        champ.update!(prefilled: true, value: 'modified', prefilled_original_value: { 'value' => 'original' })
      end

      it 'reverts on the buffer stream champ and responds with turbo_stream' do
        subject
        dossier.reload
        buffer_champ = dossier.with_update_stream(user) { dossier.public_root_champs.first }
        expect(buffer_champ.value).to eq('original')
        expect(buffer_champ.prefilled_original_value).to eq({ 'value' => 'original' })
        expect(response).to have_http_status(:success)
        expect(response.media_type).to eq('text/vnd.turbo-stream.html')
      end
    end

    context 'when dossier is not editable (en_instruction)' do
      let(:dossier) { create(:dossier, :en_instruction, user:, procedure:) }

      it 'redirects' do
        subject
        expect(response).to redirect_to(dossier_path(dossier))
      end
    end
  end

  private

  def find_champ_by_stable_id(dossier, stable_id)
    dossier.champ_data.joins(:type_de_champ).find_by(types_de_champ: { stable_id: stable_id })
  end
end
