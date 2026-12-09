# frozen_string_literal: true

describe Instructeurs::GroupeInstructeursController, type: :controller do
  render_views
  let(:administrateur) { create(:administrateur) }
  let(:instructeur) { administrateur.instructeur }
  let(:procedure) { create(:procedure, :published, administrateurs: [administrateur]) }
  let!(:gi_1_1) { procedure.defaut_groupe_instructeur }
  let!(:gi_1_2) { create(:groupe_instructeur, label: 'groupe instructeur 2', procedure: procedure) }

  let(:procedure2) { create(:procedure, :published) }
  let!(:gi_2_2) { create(:groupe_instructeur, label: 'groupe instructeur 2 2', procedure: procedure2) }

  before do
    gi_1_2.instructeurs << instructeur
    sign_in(instructeur.user)
  end

  describe "before_action: ensure_allowed!" do
    it "is present" do
      before_actions = Instructeurs::GroupeInstructeursController
        ._process_action_callbacks
        .filter { |process_action_callbacks| process_action_callbacks.kind == :before }
        .map(&:filter)

      expect(before_actions).to include(:ensure_allowed!)
    end
  end

  describe '#index (plus, ensure_allowed!)' do
    context 'when i own the procedure' do
      before { get :index, params: { procedure_id: procedure.id } }

      it 'titles the page with a h2 under the procedure h1' do
        expect(response).to have_http_status(:ok)
        expect(response.body).to have_selector('main h1', count: 1)
        expect(response.body).to have_selector('h2.fr-h4', text: 'Gestion des instructeurs')
        expect(response.body).to have_selector('main h2', count: 1)
        expect(response.body).to have_selector('main h3', text: 'Liste des groupes')
      end
    end

    context 'when i am an instructeur of the procedure and instructeurs_self_management_enabled is true' do
      let(:procedure) { create(:procedure, :published, instructeurs_self_management_enabled: true) }
      before { get :index, params: { procedure_id: procedure.id } }

      it 'when a procedure has multiple groups' do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include(gi_1_2.label)
        expect(response.body).not_to include(gi_1_1.label)
        expect(response.body).not_to include(gi_2_2.label)
      end

      it 'names the group in each view link' do
        expect(response.body).to have_link("voir le groupe « #{gi_1_2.label} »", href: instructeur_groupe_path(procedure, gi_1_2))
      end
    end

    context 'when i am an instructor of the procedure, and instructeurs_self_management_enabled is false' do
      let(:procedure) { create(:procedure, :published, :new_administrateur, instructeurs_self_management_enabled: false) }
      before { get :index, params: { procedure_id: procedure.id } }

      it "works" do
        expect(response).to have_http_status(:redirect)
        expect(flash.alert).to eq("Vous n’avez pas le droit de gérer les instructeurs de cette démarche")
      end

      context 'when the instructeur uses the english interface' do
        let(:instructeur) { create(:instructeur, user: create(:user, locale: 'en')) }

        it "translates the alert" do
          expect(flash.alert).to eq("You are not allowed to manage the reviewers of this procedure")
        end
      end
    end

    context 'i am an instructor, not on the procedure' do
      let(:procedure) { create(:procedure, :published, :new_administrateur, instructeurs_self_management_enabled: true) }
      before do
        sign_in(create(:instructeur).user)
        get :index, params: { procedure_id: procedure.id }
      end

      it "works" do
        expect(response).to have_http_status(:redirect)
        expect(flash.alert).to eq("Vous n’avez pas accès à cette démarche")
      end
    end
  end

  describe '#show' do
    context 'as an instructeur of a group, with self management enabled' do
      render_views

      let(:instructeur) { create(:instructeur) }

      before do
        procedure.update(instructeurs_self_management_enabled: true)
        get :show, params: { procedure_id: procedure.id, id: gi_1_2.id }
      end

      it 'titles the group with a h2 under the procedure h1' do
        expect(response).to have_http_status(:ok)
        expect(response.body).to have_selector('main h1', count: 1)
        expect(response.body).to have_selector('h2.fr-h4', text: gi_1_2.label)
        expect(response.body).not_to have_selector('main h4')
        expect(response.body).to have_selector('main h2', count: 1)
        expect(response.body).to have_selector('h3#affectation-instructeurs')
        expect(response.body).to have_selector('h3#informations-contact')
      end

      it 'tells which email domain can be added' do
        expect(response.body).to have_selector('#instructeur-emails-domain-hint')
        expect(response.body).to include("Seules les adresses du même domaine que la vôtre (@#{instructeur.email_domain}) peuvent être ajoutées.")
      end
    end

    context 'as an instructeur of a group, with the email domain restriction disabled' do
      let(:instructeur) { create(:instructeur) }

      before do
        procedure.update(instructeurs_self_management_enabled: true, self_management_restricted_to_email_domain: false)
        get :show, params: { procedure_id: procedure.id, id: gi_1_2.id }
      end

      it 'does not tell which email domain can be added' do
        expect(response).to have_http_status(:ok)
        expect(response.body).not_to have_selector('#instructeur-emails-domain-hint')
      end
    end

    context 'breadcrumbs' do
      let(:libelle) { 'Une démarche au libellé bien trop long pour tenir dans le fil d’Ariane' }
      let(:truncated_libelle) { libelle.truncate_words(10) }

      before do
        procedure.update!(libelle:, routing_enabled:)
        get :show, params: { procedure_id: procedure.id, id: gi_1_2.id }
      end

      context 'with routing' do
        let(:routing_enabled) { true }

        it 'truncates the procedure label and names the review groups step after its page' do
          expect(response.body).to have_link(truncated_libelle, href: instructeur_procedure_path(procedure))
          expect(response.body).to have_link('Gestion des instructeurs', href: instructeur_groupes_path(procedure))
        end
      end

      context 'without routing' do
        let(:routing_enabled) { false }

        it 'truncates the procedure label, has no review groups step and names the last step after the menu link' do
          expect(response.body).to have_link(truncated_libelle, href: instructeur_procedure_path(procedure))
          expect(response.body).not_to have_link(href: instructeur_groupes_path(procedure))
          expect(response.body).to have_selector('.fr-breadcrumb__list li:last-child [aria-current="page"]', text: 'Gestion des instructeurs')
        end
      end
    end
  end

  describe '#add_instructeurs' do
    before do
      allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur).and_call_original
      allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs).and_call_original
    end

    subject do
      post :add_instructeurs,
        params: {
          procedure_id: procedure.id,
          id: gi_1_2.id,
          emails: [new_instructeur_email],
        }
    end

    context 'of a new instructeur' do
      let(:new_instructeur_email) { "new_instructeur@#{instructeur.email_domain}" }
      before { subject }

      it "works" do
        expect(gi_1_2.instructeurs.map(&:email)).to include(new_instructeur_email)
        expect(flash.notice).to be_present
        expect(subject).to redirect_to(instructeur_groupe_path(procedure, gi_1_2))
        expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur).with(instance_of(Instructeur), gi_1_2, anything)
        expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
      end
    end

    context 'when the instructeur reads the site in English' do
      let(:new_instructeur_email) { "new_instructeur@#{instructeur.email_domain}" }

      before do
        instructeur.user.update!(locale: 'en')
        subject
      end

      it 'calls the groupe instructeur a review group' do
        expect(flash.notice).to eq("The reviewer #{new_instructeur_email} was assigned to the review group ‘groupe instructeur 2’.")
      end
    end

    context 'of an instructeur already known and with email verified' do
      let(:known_instructeur) { create(:instructeur, :email_verified, email: "connu@#{instructeur.email_domain}") }
      let(:new_instructeur_email) { known_instructeur.email }

      before { subject }

      it "works" do
        expect(gi_1_2.instructeurs.map(&:email)).to include(new_instructeur_email)
        expect(flash.notice).to be_present
        expect(subject).to redirect_to(instructeur_groupe_path(procedure, gi_1_2))
        expect(GroupeInstructeurMailer).not_to have_received(:confirm_and_notify_added_instructeur)
        expect(GroupeInstructeurMailer).to have_received(:notify_added_instructeurs)
      end
    end

    context 'of an instructeur already known that has received a invitation email long time ago' do
      let(:known_instructeur) { create(:instructeur, user: create(:user, email: "connu@#{instructeur.email_domain}", reset_password_sent_at: 10.days.ago)) }
      let(:new_instructeur_email) { known_instructeur.email }

      before { subject }

      it "works" do
        expect(gi_1_2.instructeurs.map(&:email)).to include(new_instructeur_email)
        expect(flash.notice).to be_present
        expect(subject).to redirect_to(instructeur_groupe_path(procedure, gi_1_2))
        expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur)
        expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
      end
    end

    context 'of an instructeur already in the group' do
      let(:new_instructeur_email) { instructeur.email }
      before do
        instructeur.user.update(email_verified_at: 1.day.ago)
        subject
      end

      it "works" do
        expect(subject).to redirect_to(instructeur_groupe_path(procedure, gi_1_2))
        expect(GroupeInstructeurMailer).not_to have_received(:confirm_and_notify_added_instructeur)
        expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
      end
    end

    context 'invalid email' do
      let(:new_instructeur_email) { 'invalid' }

      it "works" do
        expect { subject }.not_to enqueue_email
        expect(flash.alert).to include(new_instructeur_email)
        expect(GroupeInstructeurMailer).not_to have_received(:confirm_and_notify_added_instructeur)
        expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
      end
    end

    context 'when an instructeur on self management procedure adds an email from another domain' do
      let(:instructeur) { create(:instructeur, email: 'moi@interieur.gouv.fr') }
      let(:procedure) { create(:procedure, :published, instructeurs_self_management_enabled: true) }
      let(:new_instructeur_email) { 'quelquun@gmail.com' }

      before { expect(instructeur.user.administrateur).to be_nil }

      it 'is rejected' do
        expect { subject }.not_to enqueue_email
        expect(flash.alert).to include(new_instructeur_email)
        expect(gi_1_2.reload.instructeurs.map(&:email)).not_to include(new_instructeur_email)
      end
    end

    context 'when an instructeur also administrateur adds an email from another domain' do
      let(:new_instructeur_email) { 'user@test.com' }

      it 'is still rejected, the restriction applies to anyone using instructeur interface' do
        expect { subject }.not_to enqueue_email
        expect(flash.alert).to include(new_instructeur_email)
        expect(GroupeInstructeurMailer).not_to have_received(:confirm_and_notify_added_instructeur)
        expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
      end
    end

    context 'with a mix of valid and invalid domains' do
      it 'adds only the valid one' do
        good = "collegue@#{instructeur.email_domain}"
        bad = 'quelquun@gmail.com'
        post :add_instructeurs, params: { procedure_id: procedure.id, id: gi_1_2.id, emails: [good, bad] }

        expect(gi_1_2.reload.instructeurs.map(&:email)).to include(good)
        expect(gi_1_2.instructeurs.map(&:email)).not_to include(bad)
        expect(flash.alert).to include(bad)
      end
    end

    context 'when the email domain restriction is disabled' do
      let(:instructeur) { create(:instructeur, email: 'moi@interieur.gouv.fr') }
      let(:procedure) { create(:procedure, :published, instructeurs_self_management_enabled: true, self_management_restricted_to_email_domain: false) }
      let(:new_instructeur_email) { 'quelquun@gmail.com' }

      before { subject }

      it 'adds the instructeur from another domain' do
        expect(gi_1_2.instructeurs.map(&:email)).to include(new_instructeur_email)
        expect(flash.notice).to be_present
        expect(subject).to redirect_to(instructeur_groupe_path(procedure, gi_1_2))
        expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur).with(instance_of(Instructeur), gi_1_2, anything)
        expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
      end
    end

    context 'IDOR: when the group belongs to a different procedure' do
      let(:procedure_b) { create(:procedure, :published, instructeurs_self_management_enabled: false) }
      let!(:gi_b) { create(:groupe_instructeur, label: 'groupe of procedure b', procedure: procedure_b) }

      before { gi_b.instructeurs << instructeur }

      it 'raises RecordNotFound instead of adding an instructeur to the foreign group' do
        expect {
          post :add_instructeurs,
            params: {
              procedure_id: procedure.id,
              id: gi_b.id,
              emails: ['attacker@example.com'],
            }
        }.to raise_error(ActiveRecord::RecordNotFound)

        expect(gi_b.reload.instructeurs.map(&:email)).not_to include('attacker@example.com')
      end
    end
  end

  describe '#remove_instructeur' do
    let(:new_instructeur) { create(:instructeur) }
    let(:dossier) { create(:dossier) }

    before do
      gi_1_1.instructeurs << instructeur << new_instructeur
      gi_1_1.dossiers << dossier
      new_instructeur.followed_dossiers << dossier
    end

    def remove_instructeur(instructeur)
      delete :remove_instructeur,
        params: {
          procedure_id: procedure.id,
          id: gi_1_1.id,
          instructeur: { id: instructeur.id },
        }
    end

    context 'when there are many instructeurs' do
      before { remove_instructeur(new_instructeur) }

      it "works" do
        expect(gi_1_1.instructeurs).to include(instructeur)
        expect(gi_1_1.reload.instructeurs.count).to eq(1)
        expect(new_instructeur.reload.follows.count).to eq(0)
        expect(response).to redirect_to(instructeur_groupe_path(procedure, gi_1_1))
      end
    end

    context 'when there is only one instructeur' do
      before do
        remove_instructeur(new_instructeur)
        remove_instructeur(instructeur)
      end

      it "works" do
        expect(gi_1_1.instructeurs).to include(instructeur)
        expect(gi_1_1.instructeurs.count).to eq(1)
        expect(flash.alert).to eq('Suppression impossible : il doit y avoir au moins un instructeur dans le groupe')
        expect(response).to redirect_to(instructeur_groupe_path(procedure, gi_1_1))
      end
    end

    context 'IDOR: when the group belongs to a different procedure' do
      let(:procedure_b) { create(:procedure, :published, instructeurs_self_management_enabled: false) }
      let!(:gi_b) { create(:groupe_instructeur, label: 'groupe of procedure b', procedure: procedure_b) }
      let(:victim_instructeur) { create(:instructeur) }

      before do
        gi_b.instructeurs << instructeur << victim_instructeur
      end

      it 'raises RecordNotFound instead of removing an instructeur from the foreign group' do
        expect {
          delete :remove_instructeur,
            params: {
              procedure_id: procedure.id,
              id: gi_b.id,
              instructeur: { id: victim_instructeur.id },
            }
        }.to raise_error(ActiveRecord::RecordNotFound)

        expect(gi_b.reload.instructeurs).to include(victim_instructeur)
      end
    end

    context 'when the instructeur id belongs to an instructeur of another group' do
      let(:other_instructeur) { create(:instructeur, email: 'other-instructeur@example.com') }

      before do
        gi_2_2.instructeurs << other_instructeur
        delete :remove_instructeur,
          params: {
            procedure_id: procedure.id,
            id: gi_1_1.id,
            instructeur: { id: other_instructeur.id },
          }
      end

      it 'does not reference the other instructeur email in flash messages' do
        expect(flash[:notice].to_s).not_to include(other_instructeur.email)
        expect(flash[:alert].to_s).not_to include(other_instructeur.email)
      end

      it 'does not remove the instructeur from their own group' do
        expect(gi_2_2.reload.instructeurs).to include(other_instructeur)
      end
    end
  end

  describe '#add_signature' do
    let(:signature) { fixture_file_upload('spec/fixtures/files/black.png', 'image/png') }
    let(:signature_params) { { groupe_instructeur: { signature: } } }

    before do
      post :add_signature, params: { procedure_id: procedure.id, id: gi_1_2.id, **signature_params }
    end

    it "works" do
      expect(response).to redirect_to(instructeur_groupe_path(procedure, gi_1_2))
      expect(gi_1_2.reload.signature).to be_attached
    end

    context 'without a file' do
      # the browser drops an empty file input, so the form sends no groupe_instructeur at all
      let(:signature_params) { {} }

      it 'renders the group again with an error' do
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Aucun fichier joint pour le tampon de l’attestation")
        expect(gi_1_2.reload.signature).not_to be_attached
      end
    end
  end

  describe 'group membership scope within the same procedure' do
    # The signed-in instructeur is a member of gi_1_2 only (top-level before),
    # and targets gi_1_1, another group of the same procedure.
    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, :published, instructeurs_self_management_enabled: true) }

    describe '#show' do
      it 'does not expose the instructeurs of a group the instructeur has not joined' do
        expect {
          get :show, params: { procedure_id: procedure.id, id: gi_1_1.id }
        }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    describe '#add_instructeurs' do
      it 'does not let the instructeur join a group they are not a member of' do
        expect {
          post :add_instructeurs,
            params: { procedure_id: procedure.id, id: gi_1_1.id, emails: [instructeur.email] }
        }.to raise_error(ActiveRecord::RecordNotFound)

        expect(gi_1_1.reload.instructeurs).not_to include(instructeur)
      end
    end

    describe '#remove_instructeur' do
      let(:victim_instructeur) { create(:instructeur) }

      before { gi_1_1.instructeurs << victim_instructeur << create(:instructeur) }

      it 'does not let the instructeur remove a member from a group they have not joined' do
        expect {
          delete :remove_instructeur,
            params: { procedure_id: procedure.id, id: gi_1_1.id, instructeur: { id: victim_instructeur.id } }
        }.to raise_error(ActiveRecord::RecordNotFound)

        expect(gi_1_1.reload.instructeurs).to include(victim_instructeur)
      end
    end

    describe '#add_signature' do
      let(:signature) { fixture_file_upload('spec/fixtures/files/black.png', 'image/png') }

      it 'does not let the instructeur replace the signature of a group they have not joined' do
        expect {
          post :add_signature,
            params: { procedure_id: procedure.id, id: gi_1_1.id, groupe_instructeur: { signature: signature } }
        }.to raise_error(ActiveRecord::RecordNotFound)

        expect(gi_1_1.reload.signature).not_to be_attached
      end
    end

    context 'when the instructeur owns the procedure' do
      # Default top-level lets: instructeur is administrateur.instructeur, owner
      # of the procedure, member of gi_1_2 only — must keep procedure-wide access.
      let(:instructeur) { administrateur.instructeur }
      let(:procedure) { create(:procedure, :published, administrateurs: [administrateur]) }

      it 'still shows a group they have not joined' do
        get :show, params: { procedure_id: procedure.id, id: gi_1_1.id }

        expect(response).to have_http_status(:ok)
      end

      it 'still adds instructeurs to a group they have not joined' do
        email = "new_instructeur@#{instructeur.email_domain}"
        post :add_instructeurs,
          params: { procedure_id: procedure.id, id: gi_1_1.id, emails: [email] }

        expect(gi_1_1.reload.instructeurs.map(&:email)).to include(email)
      end
    end
  end
end
