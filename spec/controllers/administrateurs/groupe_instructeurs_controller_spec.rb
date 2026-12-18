# frozen_string_literal: true

describe Administrateurs::GroupeInstructeursController, type: :controller do
  render_views
  include Logic

  before_all { seed "cases/routage" }

  let(:admin) { administrateurs.default }
  let(:procedure) { procedures.routee }

  let!(:gi_1_1) { procedure.defaut_groupe_instructeur }
  let!(:gi_1_2) { procedure.defaut_groupe_instructeur.other_groupe_instructeurs.first }

  let(:procedure2) { create(:procedure, :routee, :published) }
  let!(:gi_2_2) { procedure2.defaut_groupe_instructeur.other_groupe_instructeurs.first }

  before { sign_in(admin.user) }

  describe '#index' do
    context 'of a procedure I own' do
      before { get :index, params: }

      context 'when a procedure has multiple groups' do
        let(:params) { { procedure_id: procedure.id } }

        it do
          expect(response).to have_http_status(:ok)
          expect(response.body).to include(gi_1_1.label)
          expect(response.body).to include(gi_1_2.label)
        end

        context 'when there is a search' do
          let(:params) { { procedure_id: procedure.id, q: 'deuxième' } }

          it do
            expect(assigns(:groupes_instructeurs)).to match_array([gi_1_2])
          end
        end

        context 'when filtering groups to configure' do
          let(:params) { { procedure_id: procedure.id, filter: '1' } }

          it { expect(response).to have_http_status(:ok) }
        end
      end
    end

    context 'when the routing alert is on' do
      before do
        procedure.update!(routing_alert: true)
        get :index, params: { procedure_id: procedure.id }
      end

      it 'asks to configure the rules of the open groups before routing' do
        expect(response.body).to include('pas encore été routés')
        expect(response.parsed_body.css('.sticky-header a').map(&:text)).to eq([gi_1_2.label])
        expect(response.parsed_body.at_css('.sticky-header button')).to have_attribute('disabled')
        expect(response.parsed_body.at_css('.sticky-header button')['data-turbo-confirm']).not_to include('groupes fermés')
      end
    end

    context 'when the routing alert is on and more than three open groups have no rule' do
      before do
        ['groupe A', 'groupe B', 'groupe C'].each { procedure.groupe_instructeurs.create!(label: it) }
        procedure.update!(routing_alert: true)
        get :index, params: { procedure_id: procedure.id }
      end

      it 'names three of them and counts the others' do
        expect(response.parsed_body.css('.sticky-header a').map(&:text)).to eq([gi_1_2.label, 'groupe A', 'groupe B'])
        expect(response.parsed_body.at_css('.sticky-header span').text).to include('groupe B et 1 autre groupe.')
      end
    end

    context 'when the routing alert is on and only the default group and a closed group have no rule' do
      before do
        gi_1_2.update!(routing_rule: ds_eq(constant(true), constant(true)))
        procedure.groupe_instructeurs.create!(label: 'groupe fermé', closed: true)
        procedure.update!(routing_alert: true)
        get :index, params: { procedure_id: procedure.id }
      end

      it 'lets the admin launch the routing' do
        expect(response.parsed_body.at_css('.sticky-header span').text).to include('selon les règles de routage actuelles')
        expect(response.parsed_body.css('.sticky-header a')).to be_empty
        expect(response.parsed_body.at_css('.sticky-header button')).not_to have_attribute('disabled')
        expect(response.parsed_body.at_css('.sticky-header button')['data-turbo-confirm']).to include('groupes fermés seront eux aussi redistribués')
      end
    end

    context 'with every modal of the page' do
      let(:modal_html) { response.body }

      before { get :index, params: { procedure_id: procedure.id }, flash: { routing_mode: 'custom' } }

      it_behaves_like 'a labelled DSFR modal', 'modal-add-groupe'

      it_behaves_like 'a labelled DSFR modal', 'modal-import'

      it_behaves_like 'a labelled DSFR modal', 'routing-mode-modal'
    end
  end

  describe '#show' do
    context 'of a group I belong to' do
      before { get :show, params: { procedure_id: procedure.id, id: gi_1_1.id } }

      it 'does not restrict the email domain' do
        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include('Seules les adresses du même domaine')
      end

      it 'keeps the group sections as h2' do
        expect(response.body).to have_selector('h2#affectation-instructeurs')
        expect(response.body).to have_selector('h2#informations-contact')
      end
    end

    context 'when the routage is not activated on the procedure' do
      let(:procedure) { create :procedure, administrateur: admin, instructeurs: [instructeur_assigned_1, instructeur_assigned_2] }
      let!(:instructeur_assigned_1) { create :instructeur, email: 'instructeur_1@ministere-a.gouv.fr', administrateurs: [admin] }
      let!(:instructeur_assigned_2) { create :instructeur, email: 'instructeur_2@ministere-b.gouv.fr', administrateurs: [admin] }
      let!(:instructeur_not_assigned_1) { create :instructeur, email: 'instructeur_3@ministere-a.gouv.fr', administrateurs: [admin] }
      let!(:instructeur_not_assigned_2) { create :instructeur, email: 'instructeur_4@ministere-b.gouv.fr', administrateurs: [admin] }
      subject! { get :show, params: { procedure_id: procedure.id, id: gi_1_1.id } }

      it 'sets the assigned and not assigned instructeurs' do
        expect(response.status).to eq(200)
        expect(assigns(:instructeurs)).to match_array([instructeur_assigned_1, instructeur_assigned_2])
        expect(assigns(:available_instructeur_emails)).to match_array(['instructeur_3@ministere-a.gouv.fr', 'instructeur_4@ministere-b.gouv.fr'])
      end
    end

    context 'group with routing rule matching tdc' do
      let!(:drop_down_tdc) { create(:type_de_champ_drop_down_list, procedure: procedure, drop_down_options: options) }
      let(:options) { ['Premier choix', 'Deuxième choix', 'Troisième choix'] }

      before do
        gi_1_1.update(routing_rule: ds_eq(champ_value(drop_down_tdc.stable_id), constant('Deuxième choix')))
        get :show, params: { procedure_id: procedure.id, id: gi_1_1.id }
      end

      it do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('Deuxième choix')
        expect(response.body).not_to include('règle invalide')
      end
    end

    context 'group with routing rule not matching tdc' do
      let!(:drop_down_tdc) { create(:type_de_champ_drop_down_list, procedure: procedure, drop_down_options: options) }
      let(:options) { ['parmesan', 'brie', 'morbier'] }

      before do
        gi_1_1.update(routing_rule: ds_eq(champ_value(drop_down_tdc.stable_id), constant(gi_1_1.label)))
        get :show, params: { procedure_id: procedure.id, id: gi_1_1.id }
      end

      it do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('règle invalide')
      end
    end
  end

  describe '#create' do
    before do
      post :create,
        params: {
          procedure_id: procedure.id,
          groupe_instructeur: { label: label },
        }
    end

    context 'with a valid name' do
      let(:label) { "nouveau_groupe" }

      it do
        expect(flash.notice).to be_present
        expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure, procedure.groupe_instructeurs.last))
        expect(procedure.groupe_instructeurs.count).to eq(3)
      end
    end

    context 'with an invalid group name' do
      let(:label) { gi_1_1.label }

      it do
        expect(response).to render_template(:index)
        expect(procedure.groupe_instructeurs.count).to eq(2)
        expect(flash.alert).to be_present
      end
    end
  end

  describe '#destroy' do
    def delete_group(group)
      delete :destroy,
        params: {
          procedure_id: procedure.id,
          id: group.id,
        }
    end

    context 'default group' do
      before do
        delete_group gi_1_1
      end

      it 'verifies flash alerts and redirections' do
        expect(flash.alert).to be_present
        expect(flash.alert).to eq "Suppression impossible : le groupe « défaut » est le groupe par défaut."
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
        expect(procedure.groupe_instructeurs.count).to eq(2)
      end
    end

    context 'with many groups' do
      context 'of a group that can be deleted' do
        before { delete_group gi_1_2 }

        it 'deletes the group and updates routing' do
          expect(flash.notice).to eq "le groupe « deuxième groupe » a été supprimé et le routage a été désactivé."
          expect(procedure.groupe_instructeurs.count).to eq(1)
          expect(procedure.reload.routing_enabled?).to eq(false)
          expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
        end
      end

      context 'of a group with dossiers, that cannot be deleted' do
        let!(:dossier12) { create(:dossier, procedure: procedure, state: Dossier.states.fetch(:en_construction), groupe_instructeur: gi_1_2) }
        before { delete_group gi_1_2 }

        it 'attempts to delete a group with active dossiers and fails' do
          expect(flash.alert).to be_present
          expect(procedure.groupe_instructeurs.count).to eq(2)
          expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
        end
      end
    end
  end

  describe '#reaffecter_dossiers' do
    let!(:gi_1_3) { create(:groupe_instructeur, label: 'groupe instructeur 3', procedure: procedure) }

    before do
      get :reaffecter_dossiers,
        params: {
          procedure_id: procedure.id,
          id: gi_1_2.id,
        }
    end

    it 'checks response and body content' do
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Le groupe « deuxième groupe » contient des dossiers. Afin de procéder à sa suppression, vous devez réaffecter ses dossiers à l’un des 2 autres groupes instructeurs.")
    end
  end

  describe '#reaffecter' do
    let!(:gi_1_3) { create(:groupe_instructeur, label: 'groupe instructeur 3', procedure: procedure) }
    let!(:dossier12) { create(:dossier, :en_construction, :with_individual, procedure: procedure, groupe_instructeur: gi_1_1) }
    let!(:instructeur) { create(:instructeur) }

    describe 'when the new group is a group of the procedure' do
      before do
        post :reaffecter,
          params: {
            procedure_id: procedure.id,
            id: gi_1_1.id,
            target_group: gi_1_2.id,
          }
        dossier12.reload
      end

      it do
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
        expect(gi_1_2.dossiers.last.id).to be(dossier12.id)
        expect(dossier12.groupe_instructeur.id).to be(gi_1_2.id)
        expect(dossier12.dossier_assignment.dossier_id).to be(dossier12.id)
        expect(dossier12.dossier_assignment.groupe_instructeur_id).to be(gi_1_2.id)
        expect(dossier12.dossier_assignment.assigned_by).to eq(admin.email)
      end
    end

    describe 'when the target group is not a possible group' do
      subject {
        post :reaffecter,
          params:
            {
              procedure_id: procedure.id,
              id: gi_1_1.id,
              target_group: gi_2_2.id,
            }
      }
      before do
        dossier12.reload
        subject
      end

      it do
        expect(response).to redirect_to(reaffecter_dossiers_admin_procedure_groupe_instructeur_path(procedure, gi_1_1))
        expect(flash.alert).to eq "Veuillez sélectionner un groupe instructeur dans la liste ci-dessous"
      end
    end
  end

  describe '#destroy_all_groups_but_defaut' do
    let!(:dossierA) { create(:dossier, :en_construction, :with_individual, procedure: procedure, groupe_instructeur: gi_1_2) }
    let!(:dossierB) { create(:dossier, :en_construction, :with_individual, procedure: procedure, groupe_instructeur: gi_1_2) }

    before do
      post :destroy_all_groups_but_defaut,
           params: {
             procedure_id: procedure.id,
           }
      dossierA.reload
      dossierB.reload
    end

    it do
      expect(dossierA.groupe_instructeur.id).to be(procedure.defaut_groupe_instructeur.id)
      expect(dossierB.groupe_instructeur.id).to be(procedure.defaut_groupe_instructeur.id)
      expect(dossierA.dossier_assignment.dossier_id).to be(dossierA.id)
      expect(dossierB.dossier_assignment.dossier_id).to be(dossierB.id)
      expect(dossierA.dossier_assignment.groupe_instructeur_id).to be(procedure.defaut_groupe_instructeur.id)
      expect(dossierB.dossier_assignment.groupe_instructeur_id).to be(procedure.defaut_groupe_instructeur.id)
      expect(dossierA.dossier_assignment.assigned_by).to eq(admin.email)
      expect(dossierB.dossier_assignment.assigned_by).to eq(admin.email)
    end
  end
  describe '#update' do
    let(:new_name) { 'nouveau nom du groupe' }
    let!(:procedure_non_routee) { create(:procedure, :published, :for_individual, administrateurs: [admin]) }
    let!(:gi_1_1) { procedure_non_routee.defaut_groupe_instructeur }

    before do
      patch :update,
        params: {
          procedure_id: procedure_non_routee.id,
          id: gi_1_1.id,
          groupe_instructeur: { label: new_name },
        }
      gi_1_1.reload
    end

    it do
      expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure_non_routee, gi_1_1))
      expect(gi_1_1.label).to eq(new_name)
      expect(gi_1_1.closed).to eq(false)
      expect(flash.notice).to be_present
    end

    context 'when the name is already taken' do
      let!(:gi_1_2) { procedure_non_routee.groupe_instructeurs.create(label: 'deuxième groupe') }
      let(:new_name) { gi_1_2.label }

      it do
        expect(gi_1_1.label).not_to eq(new_name)
        expect(flash.alert).to eq(['Le libellé est déjà utilisé(e)'])
      end
    end
  end

  describe '#update_state' do
    let!(:procedure_non_routee) { create(:procedure, :published, :for_individual, administrateurs: [admin]) }
    let!(:group) { procedure_non_routee.groupe_instructeurs.create(label: 'groupe_instructeur') }

    before do
      patch :update_state,
            params: {
              procedure_id: procedure_non_routee.id,
              groupe_instructeur_id: group.id,
              closed: closed_value,
            }
      group.reload
    end

    context 'when we try to enable a groupe instructeur' do
      let(:closed_value) { '0' }

      it do
        expect(subject).to redirect_to admin_procedure_groupe_instructeur_path(procedure_non_routee, group)
        expect(group.closed).to eq(false)
        expect(flash.notice).to eq('Le groupe « groupe_instructeur » est activé.')
      end
    end

    context 'when we try to disable a groupe instructeur' do
      let(:closed_value) { '1' }

      it do
        expect(subject).to redirect_to admin_procedure_groupe_instructeur_path(procedure_non_routee, group)
        expect(group.closed).to eq(true)
        expect(flash.notice).to eq('Le groupe « groupe_instructeur » est désactivé.')
      end
    end
  end

  describe '#add_instructeurs_procedure_non_routee' do
    # faire la meme chose sur une procedure non routee
    let(:procedure_non_routee) { create(:procedure, administrateur: admin) }
    let(:emails) { ['instructeur_3@ministere_a.gouv.fr', 'instructeur_4@ministere_b.gouv.fr'] }
    let(:manager) { false }
    before {
      procedure_non_routee.administrateurs_procedures.where(administrateur: admin).update_all(manager:)
    }
    subject { post :add_instructeurs, params: { emails: emails, procedure_id: procedure_non_routee.id, id: procedure_non_routee.defaut_groupe_instructeur.id } }
    context 'when all emails are valid' do
      let(:emails) { ['test@b.gouv.fr', 'test2@b.gouv.fr'] }
      it do
        expect(subject).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure_non_routee))
        expect(subject.request.flash[:alert]).to be_nil
        expect(subject.request.flash[:notice]).to be_present
      end
    end

    context 'when there is at least one bad email' do
      let(:emails) { ['badmail', 'instructeur2@gmail.com'] }
      it do
        expect(subject).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure_non_routee))
        expect(subject.request.flash[:alert]).to be_present
        expect(subject.request.flash[:notice]).to be_present
      end
    end

    context 'when the admin wants to assign an instructor who is already assigned on this procedure' do
      let(:instructeur) { create(:instructeur) }
      before { procedure_non_routee.groupe_instructeurs.first.add_instructeurs(emails: [instructeur.user.email]) }
      let(:emails) { [instructeur.email] }
      it { expect(subject).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure_non_routee)) }
    end

    context 'when signed in admin comes from manager' do
      let(:manager) { true }
      it { is_expected.to have_http_status(:forbidden) }
    end
  end

  describe '#add_instructeurs' do
    let!(:instructeur) { create(:instructeur) }
    let(:do_request) do
      post :add_instructeurs,
        params: {
          procedure_id: procedure.id,
          id: gi_1_2.id,
          emails: new_instructeur_emails,
        }
    end

    before { gi_1_2.instructeurs << instructeur }

    context 'of news instructeurs' do
      let!(:user_email_verified) { create(:user, :with_email_verified) }
      let!(:instructeur_email_verified) { create(:instructeur, user: user_email_verified) }
      let!(:instructeur_email_not_verified) { create(:instructeur, user: create(:user, { reset_password_sent_at: 1.day.ago })) }
      let!(:instructeur_email_not_verified_but_received_invitation_long_time_ago) { create(:instructeur, user: create(:user, { reset_password_sent_at: 10.days.ago })) }
      let(:new_instructeur_emails) { ['new_i1@gmail.com', 'new_i2@gmail.com', instructeur_email_verified.email, instructeur_email_not_verified.email, instructeur_email_not_verified_but_received_invitation_long_time_ago.email] }

      before do
        allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
          .and_return(double(deliver_later: true))

        allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur)
          .and_return(double(deliver_later: true))
        do_request
      end

      it 'validates changes and responses' do
        expect(gi_1_2.instructeurs.pluck(:email)).to include(*new_instructeur_emails)
        expect(flash.notice).to be_present
        expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure, gi_1_2))
        expect(procedure.routing_enabled?).to be_truthy
        expect(GroupeInstructeurMailer).to have_received(:notify_added_instructeurs).with(
          gi_1_2,
          [instructeur_email_verified],
          admin.email
        )
      end

      it "calls GroupeInstructeurMailer with the right params" do
        expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur).with(
          User.find_by(email: 'new_i1@gmail.com').instructeur,
          gi_1_2,
          admin.email
        )

        expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur).with(
          User.find_by(email: 'new_i2@gmail.com').instructeur,
          gi_1_2,
          admin.email
        )

        expect(GroupeInstructeurMailer).not_to have_received(:confirm_and_notify_added_instructeur).with(
          instructeur_email_not_verified,
          gi_1_2,
          admin.email
        )

        expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur).with(
          instructeur_email_not_verified_but_received_invitation_long_time_ago,
          gi_1_2,
          admin.email
        )
      end
    end

    context 'of an instructeur already in the group' do
      let(:new_instructeur_emails) { [instructeur.email] }
      before { do_request }
      it do
        expect(flash.alert).not_to be_present
        expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure, gi_1_2))
      end
    end

    context 'of more instructeurs than a flash message can list' do
      let(:new_instructeur_emails) { Array.new(25) { "new_i#{it}@gmail.com" } + Array.new(25) { "badly_formed_email_#{it}" } }
      before { do_request }

      it 'lists the first emails and counts the others, so the session cookie does not overflow' do
        expect(gi_1_2.instructeurs.pluck(:email)).to include(*new_instructeur_emails.first(25))
        expect(flash.notice).to include('new_i0@gmail.com', 'new_i9@gmail.com', 'et 15 autres')
        expect(flash.notice).not_to include('new_i10@gmail.com')
        expect(flash.alert).to include('badly_formed_email_0', 'badly_formed_email_9', 'et 15 autres')
        expect(flash.alert).not_to include('badly_formed_email_10')
      end
    end

    context 'of badly formed email' do
      let(:new_instructeur_emails) { ['badly_formed_email'] }
      before { do_request }
      it do
        expect(flash.alert).to be_present
        expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure, gi_1_2))
      end
    end

    context 'of an empty string' do
      let(:new_instructeur_emails) { [''] }
      before { do_request }
      it do
        expect(flash.alert).to be_present
        expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure, gi_1_2))
      end
    end

    context 'when connected as an administrateur from manager' do
      let(:new_instructeur_emails) { [instructeur.email] }
      before do
        admin.administrateurs_procedures.update_all(manager: true)
        do_request
      end

      it { expect(response).to have_http_status(:forbidden) }
    end
  end

  describe 'procedure restricted to ProConnect' do
    before { procedure.enable_pro_connect_restriction!(:instructeurs) }

    it 'redirects to ProConnect when the procedure requires it' do
      post :add_instructeurs, params: { procedure_id: procedure.id, id: gi_1_2.id, emails: ['new_i1@gmail.com'] }

      expect(response).to redirect_to(pro_connect_required_path)
      expect(gi_1_2.instructeurs.pluck(:email)).not_to include('new_i1@gmail.com')
    end
  end

  describe '#remove_instructeur' do
    let!(:instructeur) { create(:instructeur) }

    before do
      gi_1_1.instructeurs << admin.instructeur << instructeur
      procedure.update(routing_enabled: true)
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
      before do
        allow(GroupeInstructeurMailer).to receive(:notify_removed_instructeur)
          .and_return(double(deliver_later: true))
        remove_instructeur(admin.instructeur)
      end

      it 'verifies instructeurs and sends notifications' do
        expect(gi_1_1.instructeurs).to include(instructeur)
        expect(gi_1_1.reload.instructeurs.count).to eq(1)
        expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure, gi_1_1))
        expect(GroupeInstructeurMailer).to have_received(:notify_removed_instructeur).with(
          gi_1_1,
          admin.instructeur,
          admin.email
        )
      end
    end

    context 'when there is only one instructeur' do
      before do
        remove_instructeur(admin.instructeur)
        remove_instructeur(instructeur)
      end

      it 'validates remaining instructeur and checks alert message' do
        expect(gi_1_1.instructeurs).to include(instructeur)
        expect(gi_1_1.instructeurs.count).to eq(1)
        expect(flash.alert).to eq('Suppression impossible : il doit y avoir au moins un instructeur dans le groupe')
        expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure, gi_1_1))
      end
    end
  end

  describe '#remove_instructeur_procedure_non_routee' do
    let(:procedure_non_routee) { create :procedure, administrateur: admin, instructeurs: [instructeur_assigned_1, instructeur_assigned_2] }
    let!(:instructeur_assigned_1) { create :instructeur, email: 'instructeur_1@ministere-a.gouv.fr', administrateurs: [admin] }
    let!(:instructeur_assigned_2) { create :instructeur, email: 'instructeur_2@ministere-b.gouv.fr', administrateurs: [admin] }
    let!(:instructeur_assigned_3) { create :instructeur, email: 'instructeur_3@ministere-a.gouv.fr', administrateurs: [admin] }
    subject! { get :show, params: { procedure_id: procedure_non_routee.id, id: procedure_non_routee.defaut_groupe_instructeur.id } }
    it 'sets the assigned instructeurs' do
      expect(assigns(:instructeurs)).to match_array([instructeur_assigned_1, instructeur_assigned_2])
    end

    context 'when the instructor is assigned to the procedure' do
      subject do
        delete :remove_instructeur, params: {
          instructeur: { id: instructeur_assigned_1.id },
          procedure_id: procedure_non_routee.id,
          id: procedure_non_routee.defaut_groupe_instructeur.id,
        }
      end

      it 'processes the removal of an assigned instructeur and checks response' do
        expect(subject.request.flash[:notice]).to be_present
        expect(subject.request.flash[:alert]).to be_nil
        expect(response.status).to eq(302)
        expect(subject).to redirect_to admin_procedure_groupe_instructeurs_path(procedure_non_routee)
      end
    end

    context 'when the instructor is not assigned to the procedure' do
      subject do
        delete :remove_instructeur, params: {
          instructeur: { id: instructeur_assigned_3.id },
          procedure_id: procedure_non_routee.id,
          id: procedure_non_routee.defaut_groupe_instructeur.id,
        }
      end

      it 'attempts to remove an unassigned instructeur and validates alerts' do
        expect(subject.request.flash[:alert]).to be_present
        expect(subject.request.flash[:notice]).to be_nil
        expect(response.status).to eq(302)
        expect(subject).to redirect_to admin_procedure_groupe_instructeurs_path(procedure_non_routee)
      end
    end
  end

  describe '#import' do
    subject do
      post :import, params: { procedure_id: procedure.id, csv_file: csv_file }
    end

    context 'routed procedures' do
      context 'when the csv file is less than 1 mo and content type text/csv' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe-instructeur.csv', 'text/csv') }

        before { subject }

        it 'checks multiple response aspects after CSV upload' do
          expect(response.status).to eq(302)
          expect(procedure.groupe_instructeurs.first.label).to eq("Afrique")
          expect(flash.alert).to be_present
          expect(flash.alert).to eq("Import terminé. Cependant les adresses électroniques suivantes ne sont pas prises en compte : kara")
        end
      end

      context 'when the csv file has only one column' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/valid-instructeurs-file.csv', 'text/csv') }

        before { subject }

        it 'handles one column CSV file gracefully' do
          expect { subject }.not_to raise_error
          expect(response.status).to eq(302)
          expect(flash.alert).to be_present
          expect(flash.alert).to eq("Importation impossible, le fichier ne correspond pas au modèle. Vous pouvez partir de <a href=\"/csv/import-instructeurs-test.csv\">ce modèle</a> pour une démarche sans routage ou de <a href=\"/csv/fr/import-groupe-test.csv\">celui-ci</a> pour une démarche routée.")
        end
      end

      context 'when the file content type is application/vnd.ms-excel' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe_avec_caracteres_speciaux.csv', "application/vnd.ms-excel") }

        before { subject }

        it 'imports excel file with success notice' do
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("La liste des instructeurs a été importée avec succès")
        end
      end

      context 'when the content of csv contains special characters' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe_avec_caracteres_speciaux.csv', 'text/csv') }

        before do
          allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
            .and_return(double(deliver_later: true))
          allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur_in_many_groupes)
            .and_return(double(deliver_later: true))
          subject
        end

        it 'processes CSV with special characters and sends notifications' do
          expect(procedure.groupe_instructeurs.pluck(:label)).to match_array(["Auvergne-Rhône-Alpes", "Vendée", "défaut", "deuxième groupe"])
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("La liste des instructeurs a été importée avec succès")
          expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
          expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur_in_many_groupes).exactly(4).times
        end
      end

      context 'when csv file is in iso 8859 format' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe_iso_8859.csv', 'text/csv') }

        before do
          allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
            .and_return(double(deliver_later: true))
          allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur_in_many_groupes)
            .and_return(double(deliver_later: true))
          subject
        end

        it 'works' do
          expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
          expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur_in_many_groupes).exactly(4).times
          expect(procedure.groupe_instructeurs.pluck(:label)).to match_array(["Marne", "Loire", "deuxième groupe", "défaut"])
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("La liste des instructeurs a été importée avec succès")
        end
      end

      context 'when csv file is in iso 8859 format with invalid characters' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe_iso_8859_invalid_characters.csv', 'text/csv') }

        before do
          allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
            .and_return(double(deliver_later: true))
          allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur_in_many_groupes)
            .and_return(double(deliver_later: true))
          subject
        end

        it 'works and keep special characters' do
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("La liste des instructeurs a été importée avec succès")
          expect(procedure.groupe_instructeurs.pluck(:label)).to match_array(["Auvergne-Rhône-Alpes", "Vendée", "deuxième groupe", "défaut"])
          expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
          expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur_in_many_groupes).exactly(4).times
        end
      end

      context 'when the csv file length is more than 1 mo' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe-instructeur.csv', 'text/csv') }

        before do
          allow_any_instance_of(ActionDispatch::Http::UploadedFile).to receive(:size).and_return(3.megabytes)
          subject
        end

        it 'verifies the file size limitation' do
          expect(flash.alert).to be_present
          expect(flash.alert).to start_with("Importation impossible : le poids du fichier est supérieur à 1 Mo.")
          expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
        end
      end

      context 'when the file content type is not accepted' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/french-flag.gif', 'image/gif') }

        before { subject }

        it 'checks file format acceptance' do
          expect(flash.alert).to be_present
          expect(flash.alert).to start_with("Importation impossible : veuillez importer un fichier CSV.")
          expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
        end
      end

      context 'when a binary file is uploaded with a spoofed text/csv content type' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/french-flag.gif', 'text/csv') }

        before { subject }

        it 'rejects the file based on sniffed content type, not declared content type' do
          expect(flash.alert).to start_with("Importation impossible : veuillez importer un fichier CSV.")
          expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
        end
      end

      context 'when the headers are wrong' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/invalid-group-file.csv', 'text/csv') }

        before { subject }

        it 'validates the header format of CSV' do
          expect(flash.alert).to be_present
          expect(flash.alert).to eq("Importation impossible, le fichier ne correspond pas au modèle. Vous pouvez partir de <a href=\"/csv/import-instructeurs-test.csv\">ce modèle</a> pour une démarche sans routage ou de <a href=\"/csv/fr/import-groupe-test.csv\">celui-ci</a> pour une démarche routée.")
        end
      end

      context 'when procedure is closed' do
        let(:procedure) { procedures.close }
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe-instructeur.csv', 'text/csv') }

        before { subject }

        it 'handles imports with closed procedures' do
          expect(procedure.groupe_instructeurs.first.label).to eq("Afrique")
          expect(flash.alert).to eq("Import terminé. Cependant les adresses électroniques suivantes ne sont pas prises en compte : kara")
        end
      end

      context 'when emails are invalid' do
        let(:procedure) { procedures.close }
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe-instructeur-emails-invalides.csv', 'text/csv') }

        before do
          allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
            .and_return(double(deliver_later: true))
          subject
        end

        it 'manages CSV with invalid emails and checks for mailer action' do
          expect(flash.alert).to include("Import terminé. Cependant les adresses électroniques suivantes ne sont pas prises en compte :")
          expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
        end
      end

      context 'with overwrite and multiple new groups not including the default group' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe-import-overwrite-two-groups.csv', 'text/csv') }

        before do
          allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur_in_many_groupes)
            .and_return(double(deliver_later: true))
          allow(GroupeInstructeurMailer).to receive(:notify_removed_instructeur_from_many_groupes)
            .and_return(double(deliver_later: true))
          post :import, params: { procedure_id: procedure.id, csv_file: csv_file, overwrite: '1' }
        end

        it 'ensures defaut_groupe_instructeur is never nil after overwrite' do
          expect(response.status).to eq(302)
          expect(procedure.reload.defaut_groupe_instructeur).not_to be_nil
        end
      end
    end

    context 'unrouted procedures' do
      let(:procedure_non_routee) { create(:procedure, :published, :for_individual, administrateurs: [admin]) }

      subject do
        post :import, params: { procedure_id: procedure_non_routee.id, csv_file: csv_file }
      end

      context 'when the csv file is less than 1 mo and content type text/csv' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/instructeurs-file.csv', 'text/csv') }

        before do
          allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
            .and_return(double(deliver_later: true))
          allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur)
            .and_return(double(deliver_later: true))
          subject
        end

        it 'verifies response status, updates instructors, and sends alerts with email issues' do
          expect(response.status).to eq(302)
          expect(procedure_non_routee.instructeurs.pluck(:email)).to match_array(["kara@beta-gouv.fr", "philippe@mail.com", "lisa@gouv.fr"])
          expect(flash.alert).to be_present
          expect(flash.alert).to eq("Import terminé. Cependant les adresses électroniques suivantes ne sont pas prises en compte : eric")
          expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur).exactly(3).times
          expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
        end
      end

      context 'when the csv file has more than one column' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe-instructeur.csv', 'text/csv') }

        before { subject }

        it 'confirms multiple column CSV import, response, and routing changes' do
          expect(response.status).to eq(302)
          expect(flash.alert).to be_present
          expect(flash.alert).to eq("Import terminé. Cependant les adresses électroniques suivantes ne sont pas prises en compte : kara")
          expect(procedure_non_routee.reload.routing_enabled?).to be_truthy
        end
      end

      context 'when the file content type is application/vnd.ms-excel' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/valid-instructeurs-file.csv', "application/vnd.ms-excel") }

        before { subject }

        it 'handles excel file upload and verifies imported instructor emails' do
          expect(procedure_non_routee.instructeurs.pluck(:email)).to match_array(["kara@beta-gouv.fr", "philippe@mail.com", "lisa@gouv.fr"])
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("La liste des instructeurs a été importée avec succès")
        end
      end

      context 'when the csv file length is more than 1 mo' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/groupe-instructeur.csv', 'text/csv') }

        before do
          allow_any_instance_of(ActionDispatch::Http::UploadedFile).to receive(:size).and_return(3.megabytes)
          subject
        end

        it 'checks for file size limit and displays appropriate flash alert' do
          expect(flash.alert).to be_present
          expect(flash.alert).to start_with("Importation impossible : le poids du fichier est supérieur à 1 Mo.")
          expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure_non_routee))
        end
      end

      context 'when the file content type is not accepted' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/french-flag.gif', 'image/gif') }

        before { subject }

        it 'validates file format and displays a flash alert' do
          expect(flash.alert).to be_present
          expect(flash.alert).to start_with("Importation impossible : veuillez importer un fichier CSV.")
          expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure_non_routee))
        end
      end

      context 'when a binary file is uploaded with a spoofed text/csv content type' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/french-flag.gif', 'text/csv') }

        before { subject }

        it 'rejects the file based on sniffed content type, not declared content type' do
          expect(flash.alert).to start_with("Importation impossible : veuillez importer un fichier CSV.")
          expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure_non_routee))
        end
      end

      context 'when emails are invalid' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/instructeurs-emails-invalides.csv', 'text/csv') }

        before do
          allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
            .and_return(double(deliver_later: true))
          subject
        end

        it 'verifies email validity in CSV imports and checks for mailer not being called' do
          expect(flash.alert).to include("Import terminé. Cependant les adresses électroniques suivantes ne sont pas prises en compte :")
          expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
        end
      end

      context 'when instructeurs accounts exist' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/two-instructeurs-file.csv', 'text/csv') }
        let(:user_1) { create(:user, :with_email_verified, email: 'instructeur1@gouv.fr') }
        let(:user_2) { create(:user, :with_email_verified, email: 'instructeur2@gouv.fr') }
        let!(:instructeur_1) { create(:instructeur, user: user_1) }
        let!(:instructeur_2) { create(:instructeur, user: user_2) }

        before do
          allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
            .and_return(double(deliver_later: true))
          allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur)
            .and_return(double(deliver_later: true))
          subject
        end

        it 'sends notification without confirmation link' do
          expect(procedure_non_routee.instructeurs.pluck(:email)).to match_array(["instructeur1@gouv.fr", "instructeur2@gouv.fr"])
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("La liste des instructeurs a été importée avec succès")
          expect(GroupeInstructeurMailer).to have_received(:notify_added_instructeurs)
          expect(GroupeInstructeurMailer).not_to have_received(:confirm_and_notify_added_instructeur)
        end
      end

      context 'when instructeurs accounts do not exist' do
        let(:csv_file) { fixture_file_upload('spec/fixtures/files/two-instructeurs-file.csv', 'text/csv') }
        let(:user_1) { create(:user, email: 'instructeur1@gouv.fr') }
        let(:user_2) { create(:user, email: 'instructeur2@gouv.fr') }
        let!(:instructeur_1) { create(:instructeur, user: user_1) }
        let!(:instructeur_2) { create(:instructeur, user: user_2) }

        before do
          allow(GroupeInstructeurMailer).to receive(:notify_added_instructeurs)
            .and_return(double(deliver_later: true))
          allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur)
            .and_return(double(deliver_later: true))
          subject
        end

        it 'sends notification without confirmation link' do
          expect(procedure_non_routee.instructeurs.pluck(:email)).to match_array(["instructeur1@gouv.fr", "instructeur2@gouv.fr"])
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("La liste des instructeurs a été importée avec succès")
          expect(GroupeInstructeurMailer).not_to have_received(:notify_added_instructeurs)
          expect(GroupeInstructeurMailer).to have_received(:confirm_and_notify_added_instructeur).twice
        end
      end
    end
  end

  describe '#export_groupe_instructeurs' do
    let(:instructeur_assigned_1) { create :instructeur, email: 'instructeur_1@ministere-a.gouv.fr', administrateurs: [admin] }
    let(:instructeur_assigned_2) { create :instructeur, email: 'instructeur_2@ministere-b.gouv.fr', administrateurs: [admin] }

    subject do
      get :export_groupe_instructeurs, params: { procedure_id: procedure.id, format: :csv }
    end

    before do
      gi_1_2.instructeurs << [instructeur_assigned_1, instructeur_assigned_2]
    end

    it 'generates a CSV file containing the instructeurs and groups' do
      expect(subject.status).to eq(200)
      expect(subject.stream.body.split("\n").size).to eq(3)
      expect(subject.stream.body).to include("deuxième groupe")
      expect(subject.stream.body).to include(instructeur_assigned_1.email)
      expect(subject.stream.body).to include(instructeur_assigned_2.email)
      expect(subject.header["Content-Disposition"]).to include("#{procedure.id}-groupe-instructeurs-#{Date.today}.csv")
    end
  end

  describe '#export_contact_informations' do
    let!(:contact_info_1) { create(:contact_information, groupe_instructeur: gi_1_1, nom: 'Service A', email: 'contact@service-a.gouv.fr', telephone: '0123456789', horaires: "9h-12h\r\n14h-17h", adresse: "1 rue de la Paix\r\n75001 Paris") }
    let!(:contact_info_2) { create(:contact_information, groupe_instructeur: gi_1_2, nom: 'Service B', email: 'contact@service-b.gouv.fr', telephone: '0987654321', horaires: '8h-16h', adresse: '2 avenue des Champs, Lyon') }

    subject do
      get :export_contact_informations, params: { procedure_id: procedure.id, format: :csv }
    end

    it 'generates a CSV file containing the contact information by group' do
      expect(subject.status).to eq(200)
      expect(subject.stream.body).to include("Groupe")
      expect(subject.stream.body).to include("Nom_du_service")
      expect(subject.stream.body).to include("Service A")
      expect(subject.stream.body).to include("contact@service-a.gouv.fr")
      expect(subject.stream.body).to include("Service B")
      expect(subject.header["Content-Disposition"]).to include("#{procedure.id}-contact-informations-#{Date.today}.csv")
    end

    it 'exports the contact link' do
      contact_info_2.update!(email: nil, contact_link: 'https://example.gouv.fr/contact')

      csv = CSV.parse(subject.stream.body, headers: true)
      row = csv.find { |r| r['Groupe'] == gi_1_2.label }
      expect(row['Adresse_electronique_de_contact']).to be_nil
      expect(row['Lien_de_contact']).to eq('https://example.gouv.fr/contact')
    end

    it 'preserves newlines in CSV fields' do
      csv = CSV.parse(subject.stream.body, headers: true)
      row = csv.find { |r| r['Groupe'] == gi_1_1.label }
      expect(row['Horaires']).to eq("9h-12h\r\n14h-17h")
      expect(row['Adresse_postale']).to eq("1 rue de la Paix\r\n75001 Paris")
    end

    context 'when a group has no contact information' do
      before { contact_info_2.destroy }

      it 'includes the group with empty contact fields' do
        expect(subject.status).to eq(200)
        expect(subject.stream.body).to include("#{gi_1_2.label},,,,,,\n")
      end
    end
  end

  describe '#import_contact_informations' do
    subject do
      post :import_contact_informations, params: { procedure_id: procedure.id, csv_file: csv_file }
    end

    context 'with valid CSV' do
      let(:csv_file) { fixture_file_upload('spec/fixtures/files/import-contact-informations.csv', 'text/csv') }

      before do
        gi_1_1.update!(label: 'premier groupe')
        gi_1_2.update!(label: 'deuxième groupe')
      end

      it 'creates contact information for existing groups' do
        expect { subject }.to change { ContactInformation.count }.by(2)

        expect(flash[:notice]).to include("2 groupe(s)")

        gi_1_1.reload
        expect(gi_1_1.contact_information.nom).to eq('Service Test')
        expect(gi_1_1.contact_information.email).to eq('test@example.gouv.fr')
        expect(gi_1_1.contact_information.adresse).to eq("1 rue Test\n75001 Paris")
      end

      context 'when a group already has contact information' do
        let!(:existing_contact) { create(:contact_information, groupe_instructeur: gi_1_1, nom: 'Old Service') }

        it 'updates the existing contact information' do
          expect { subject }.to change { ContactInformation.count }.by(1)

          existing_contact.reload
          expect(existing_contact.nom).to eq('Service Test')
        end

        it 'keeps its contact link when the file has no column for it' do
          existing_contact.update!(contact_link: 'https://example.gouv.fr/contact')

          subject

          expect(existing_contact.reload.contact_link).to eq('https://example.gouv.fr/contact')
        end
      end
    end

    context 'when a group has a contact link in place of the email' do
      let(:csv_file) { fixture_file_upload('spec/fixtures/files/import-contact-informations-link.csv', 'text/csv') }

      before { gi_1_1.update!(label: 'premier groupe') }

      it 'creates the contact information with the link' do
        subject

        expect(flash[:alert]).to be_nil
        expect(gi_1_1.reload.contact_information.email).to be_nil
        expect(gi_1_1.contact_information.contact_link).to eq('https://example.gouv.fr/contact')
      end
    end

    context 'when a group does not exist' do
      let(:csv_file) { fixture_file_upload('spec/fixtures/files/import-contact-informations-not-found.csv', 'text/csv') }

      it 'shows an alert for not found groups' do
        subject
        expect(flash[:alert]).to include('Groupe Inexistant')
      end
    end

    context 'when a group fails to save (invalid data)' do
      let(:csv_file) { fixture_file_upload('spec/fixtures/files/import-contact-informations-invalid.csv', 'text/csv') }

      before { gi_1_1.update!(label: 'premier groupe') }

      it 'shows an alert for the failed group' do
        expect { subject }.not_to change { ContactInformation.count }
        expect(flash[:alert]).to include('premier groupe')
      end
    end

    context 'when the CSV has wrong headers' do
      let(:csv_file) { fixture_file_upload('spec/fixtures/files/invalid-group-file.csv', 'text/csv') }

      it 'shows an error message' do
        subject
        expect(flash[:alert]).to include('colonnes')
      end
    end

    context 'when a binary file is uploaded with a spoofed text/csv content type' do
      let(:csv_file) { fixture_file_upload('spec/fixtures/files/french-flag.gif', 'text/csv') }

      it 'rejects the file based on sniffed content type, not declared content type' do
        subject
        expect(flash[:alert]).to eq("Importation impossible : veuillez importer un fichier CSV.")
      end
    end
  end

  describe '#options' do
    context 'with a simple routable type de champ' do
      let!(:procedure) do
        create(:procedure,
               public_type_de_champs: [
                 { type: :drop_down_list, libelle: 'Votre ville', options: ['Paris', 'Lyon', 'Marseille'] },
               ],
               administrateurs: [admin])
      end
      before { get :options, params: { procedure_id: procedure.id, state: 'choix' } }

      it do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('Choix du type de configuration')
        expect(procedure.reload.routing_enabled).to be_falsey
      end
    end

    context 'with a conditionable but not simple routable type de champ' do
      let!(:procedure) do
        create(:procedure,
               public_type_de_champs: [
                 { type: :integer_number },
               ],
               administrateurs: [admin])
      end

      it 'renders the choice without configuring the routing on a GET request' do
        expect {
          get :options, params: { procedure_id: procedure.id, state: 'choix' }
        }.not_to change { procedure.groupe_instructeurs.pluck(:label) }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include('Choix du type de configuration')
        expect(procedure.reload.routing_enabled).to be_falsey
      end

      it 'offers the manual configuration through a PATCH form' do
        get :options, params: { procedure_id: procedure.id }

        wizard_path = wizard_admin_procedure_groupe_instructeurs_path(procedure)
        expect(response.body).to have_selector("form[action='#{wizard_path}'] input[name='_method'][value='patch']", visible: false)
        expect(response.body).to have_selector("form[action='#{wizard_path}'] input[name='choice[state]'][value='custom_routing']", visible: false)
        expect(response.body).not_to include(options_admin_procedure_groupe_instructeurs_path(procedure, state: :choix))
      end
    end

    context 'instructeurs_self_management_enabled toggle reflects the database value' do
      let(:selector) { 'input[name="procedure[instructeurs_self_management_enabled]"]' }

      context 'when instructeurs_self_management_enabled is true' do
        let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_self_management_enabled: true) }

        before { get :options, params: { procedure_id: procedure.id } }

        it 'renders the toggle as checked' do
          expect(response).to have_http_status(:ok)
          expect(response.body).to have_selector("#{selector}[checked=checked]")
        end
      end

      context 'when instructeurs_self_management_enabled is false' do
        let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_self_management_enabled: false) }

        before { get :options, params: { procedure_id: procedure.id } }

        it 'renders the toggle as unchecked' do
          expect(response).to have_http_status(:ok)
          expect(response.body).to have_selector(selector)
          expect(response.body).not_to have_selector("#{selector}[checked=checked]")
        end
      end
    end

    context 'instructeurs_can_edit_dossiers toggle reflects the database value' do
      let(:selector) { 'input[name="procedure[instructeurs_can_edit_dossiers]"]' }

      context 'when instructeurs_can_edit_dossiers is true' do
        let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_can_edit_dossiers: true) }

        before { get :options, params: { procedure_id: procedure.id } }

        it 'renders the toggle as checked' do
          expect(response).to have_http_status(:ok)
          expect(response.body).to have_selector("#{selector}[checked=checked]")
        end
      end

      context 'when instructeurs_can_edit_dossiers is false' do
        let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_can_edit_dossiers: false) }

        before { get :options, params: { procedure_id: procedure.id } }

        it 'renders the toggle as unchecked' do
          expect(response).to have_http_status(:ok)
          expect(response.body).to have_selector(selector)
          expect(response.body).not_to have_selector("#{selector}[checked=checked]")
        end
      end
    end

    context 'other email domains checkbox' do
      let(:selector) { 'input[type=checkbox][name="procedure[self_management_restricted_to_email_domain]"]' }

      before { get :options, params: { procedure_id: procedure.id } }

      context 'when instructeurs_self_management_enabled is false' do
        let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_self_management_enabled: false) }

        it 'does not render the checkbox' do
          expect(response).to have_http_status(:ok)
          expect(response.body).not_to have_selector(selector)
        end
      end

      context 'when the email domain restriction is enabled' do
        let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_self_management_enabled: true) }

        it 'renders the checkbox as unchecked' do
          expect(response.body).to have_selector(selector)
          expect(response.body).not_to have_selector("#{selector}[checked=checked]")
        end
      end

      context 'when the email domain restriction is disabled' do
        let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_self_management_enabled: true, self_management_restricted_to_email_domain: false) }

        it 'renders the checkbox as checked' do
          expect(response.body).to have_selector("#{selector}[checked=checked]")
        end
      end
    end
  end

  describe '#update_self_management_restricted_to_email_domain' do
    let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_self_management_enabled: true, self_management_restricted_to_email_domain:) }

    subject do
      patch :update_self_management_restricted_to_email_domain, params: {
        procedure_id: procedure.id,
        procedure: { self_management_restricted_to_email_domain: value },
      }
    end

    context 'when the admin checks the checkbox' do
      let(:self_management_restricted_to_email_domain) { true }
      let(:value) { '0' }

      it 'disables the email domain restriction' do
        expect { subject }.to change { procedure.reload.self_management_restricted_to_email_domain? }.from(true).to(false)
        expect(response).to redirect_to(options_admin_procedure_groupe_instructeurs_path(procedure))
        expect(flash.notice).to eq('Les instructeurs peuvent ajouter des adresses électroniques d’un autre domaine.')
      end
    end

    context 'when the admin unchecks the checkbox' do
      let(:self_management_restricted_to_email_domain) { false }
      let(:value) { '1' }

      it 'enables the email domain restriction' do
        expect { subject }.to change { procedure.reload.self_management_restricted_to_email_domain? }.from(false).to(true)
        expect(response).to redirect_to(options_admin_procedure_groupe_instructeurs_path(procedure))
        expect(flash.notice).to eq('Les instructeurs ne peuvent ajouter que des adresses de leur domaine.')
      end
    end
  end

  describe '#update_instructeurs_can_edit_dossiers' do
    let!(:procedure) { create(:procedure, administrateurs: [admin], instructeurs_can_edit_dossiers: false) }

    subject do
      patch :update_instructeurs_can_edit_dossiers, params: {
        procedure_id: procedure.id,
        procedure: { instructeurs_can_edit_dossiers: '1' },
      }
    end

    it 'enables the option on the procedure' do
      expect { subject }.to change { procedure.reload.instructeurs_can_edit_dossiers? }.from(false).to(true)
      expect(response).to redirect_to(options_admin_procedure_groupe_instructeurs_path(procedure))
    end
  end

  describe '#simple_routing' do
    before { get :simple_routing, params: { procedure_id: procedure.id } }

    it { expect(response.body).to include('Configuration automatique', 'Créer les groupes') }
  end

  describe '#create_simple_routing' do
    let(:column_mode) { false }

    before do
      allow(controller).to receive(:column_mode?).and_return(column_mode)
    end

    context 'with a drop_down_list type de champ' do
      let!(:procedure3) do
        create(:procedure,
               public_type_de_champs: [
                 { type: :drop_down_list, libelle: 'Votre ville', drop_down_options: ['Paris', 'Lyon', 'Marseille'], drop_down_other: true },
                 { type: :text, libelle: 'Un champ texte' },
               ],
               administrateurs: [admin])
      end

      let!(:drop_down_tdc) { procedure3.draft_revision.type_de_champs.first }
      let!(:dossier) { create(:dossier, :en_construction, procedure: procedure3) }

      before { post :create_simple_routing, params: { procedure_id: procedure3.id, create_simple_routing: { stable_id: drop_down_tdc.stable_id } } }

      it do
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure3))
        expect(flash[:routing_mode]).to eq 'simple'
        expect(procedure3.groupe_instructeurs.pluck(:label)).to match_array(['Autre', 'Paris', 'Lyon', 'Marseille'])
        expect(procedure3.groupe_instructeurs.pluck(:valid_routing_rule)).to match_array([true, true, true, true])
        expect(procedure3.groupe_instructeurs.pluck(:unique_routing_rule)).to match_array([true, true, true, true])
        expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_eq(champ_value(drop_down_tdc.stable_id), constant(Champs::DropDownListChamp::OTHER))) # the last one created
        expect(procedure3.routing_enabled).to be_truthy
        expect(procedure3.routing_alert).to be_truthy
      end

      context 'in column mode' do
        let(:column_mode) { true }
        let(:column) { champ_column_value(drop_down_tdc.columns(procedure_id: procedure3.id).first) }

        it do
          expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_eq(column, constant(Champs::DropDownListChamp::OTHER)))
        end
      end
    end

    context 'with a departements type de champ' do
      let!(:procedure3) do
        create(:procedure,
               public_type_de_champs: [{ type: :departements }],
               administrateurs: [admin])
      end

      let!(:departements_tdc) { procedure3.draft_revision.type_de_champs.first }

      before { post :create_simple_routing, params: { procedure_id: procedure3.id, create_simple_routing: { stable_id: departements_tdc.stable_id } } }

      it '', :slow do
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure3))
        expect(flash[:routing_mode]).to eq 'simple'
        expect(procedure3.groupe_instructeurs.pluck(:label)).to include("01 – Ain")
        expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_eq(champ_value(departements_tdc.stable_id), constant('01')))
        expect(procedure3.routing_enabled).to be_truthy
        expect(procedure3.routing_alert).to be_falsey
      end

      context 'in column mode' do
        let(:column_mode) { true }
        let(:column) do
          dep_column = departements_tdc
            .columns(procedure_id: procedure.id)
            .find { it.label =~ /Département/ }

          champ_column_value(dep_column)
        end

        it do
          expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_eq(column, constant('01')))
        end
      end
    end

    context 'with a regions type de champ' do
      let!(:procedure3) do
        create(:procedure,
               public_type_de_champs: [{ type: :regions }],
               administrateurs: [admin])
      end

      let!(:regions_tdc) { procedure3.draft_revision.type_de_champs.first }

      before { post :create_simple_routing, params: { procedure_id: procedure3.id, create_simple_routing: { stable_id: regions_tdc.stable_id } } }

      it do
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure3))
        expect(flash[:routing_mode]).to eq 'simple'
        expect(procedure3.groupe_instructeurs.pluck(:label)).to include("Guadeloupe")
        expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_eq(champ_value(regions_tdc.stable_id), constant('84')))
        expect(procedure3.routing_enabled).to be_truthy
      end
    end

    context 'with a pays type de champ' do
      let!(:procedure3) do
        create(:procedure,
               public_type_de_champs: [{ type: :pays }],
               administrateurs: [admin])
      end

      let!(:pays_tdc) { procedure3.draft_revision.type_de_champs.first }

      before { post :create_simple_routing, params: { procedure_id: procedure3.id, create_simple_routing: { stable_id: pays_tdc.stable_id } } }

      it '', :slow do
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure3))
        expect(flash[:routing_mode]).to eq 'simple'
        expect(procedure3.groupe_instructeurs.pluck(:label)).to include("AD – Andorre")
        expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_eq(champ_value(pays_tdc.stable_id), constant('AD')))
        expect(procedure3.routing_enabled).to be_truthy
      end

      context 'in column mode' do
        let(:column_mode) { true }
        let(:column) do
          pays_col = pays_tdc
            .columns(procedure_id: procedure3.id)
            .find { it.is_a? Columns::ChampColumn }

          champ_column_value(pays_col)
        end

        it do
          expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_eq(column, constant('AD')))
        end
      end
    end

    context 'with a communes type de champ' do
      let!(:procedure3) do
        create(:procedure,
               public_type_de_champs: [{ type: :communes }],
               administrateurs: [admin])
      end

      let!(:communes_tdc) { procedure3.draft_revision.type_de_champs.first }

      before { post :create_simple_routing, params: { procedure_id: procedure3.id, create_simple_routing: { stable_id: communes_tdc.stable_id } } }

      it '', :slow do
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure3))
        expect(flash[:routing_mode]).to eq 'simple'
        expect(procedure3.groupe_instructeurs.pluck(:label)).to include("01 – Ain")
        expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_in_departement(champ_value(communes_tdc.stable_id), constant('01')))
        expect(procedure3.routing_enabled).to be_truthy
      end

      context 'in column mode' do
        let(:column_mode) { true }
        let(:column) do
          dep_column = communes_tdc
            .columns(procedure_id: procedure3.id)
            .find { it.label =~ /Département/ }

          champ_column_value(dep_column)
        end

        it do
          expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_eq(column, constant('01')))
        end
      end
    end

    context 'with an epci type de champ' do
      let!(:procedure3) do
        create(:procedure,
               public_type_de_champs: [{ type: :epci }],
               administrateurs: [admin])
      end

      let!(:epci_tdc) { procedure3.draft_revision.type_de_champs.first }

      before { post :create_simple_routing, params: { procedure_id: procedure3.id, create_simple_routing: { stable_id: epci_tdc.stable_id } } }

      it '', :slow do
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure3))
        expect(flash[:routing_mode]).to eq 'simple'
        expect(procedure3.groupe_instructeurs.pluck(:label)).to include("01 – Ain")
        expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_in_departement(champ_value(epci_tdc.stable_id), constant('01')))
        expect(procedure3.routing_enabled).to be_truthy
      end
    end

    context 'with an address type de champ' do
      let!(:procedure3) do
        create(:procedure,
               public_type_de_champs: [{ type: :address }],
               administrateurs: [admin])
      end

      let!(:address_tdc) { procedure3.draft_revision.type_de_champs.first }

      before { post :create_simple_routing, params: { procedure_id: procedure3.id, create_simple_routing: { stable_id: address_tdc.stable_id } } }

      it '', :slow do
        expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure3))
        expect(flash[:routing_mode]).to eq 'simple'
        expect(procedure3.groupe_instructeurs.pluck(:label)).to include("01 – Ain")
        expect(procedure3.reload.defaut_groupe_instructeur.routing_rule).to eq(ds_in_departement(champ_value(address_tdc.stable_id), constant('01')))
        expect(procedure3.routing_enabled).to be_truthy
      end
    end
  end

  describe '#wizard' do
    let!(:procedure4) do
      create(:procedure,
             public_type_de_champs: [
               { type: :drop_down_list, libelle: 'Votre ville', options: ['Paris', 'Lyon', 'Marseille'] },
               { type: :text, libelle: 'Un champ texte' },
             ],
             administrateurs: [admin])
    end

    let!(:drop_down_tdc) { procedure4.draft_revision.type_de_champs.first }

    before { patch :wizard, params: { procedure_id: procedure4.id, choice: { state: 'custom_routing' } } }

    it do
      expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure4))
      expect(procedure4.groupe_instructeurs.pluck(:label)).to match_array(['Groupe 1 (à renommer et configurer)', 'Groupe 2 (à renommer et configurer)'])
      expect(procedure4.groupe_instructeurs.pluck(:valid_routing_rule)).to match_array([false, false])
      expect(procedure4.groupe_instructeurs.pluck(:unique_routing_rule)).to match_array([false, false])
      expect(procedure4.reload.routing_enabled).to be_truthy
    end
  end

  describe '#add_signature' do
    let(:signature) { fixture_file_upload('spec/fixtures/files/black.png', 'image/png') }

    before {
      post :add_signature,
      params: {
        procedure_id: procedure.id,
        id: gi_1_1.id,
        groupe_instructeur: {
          signature: signature,
        },
      }
    }

    it do
      expect(response).to redirect_to(admin_procedure_groupe_instructeur_path(procedure, gi_1_1))
      expect(gi_1_1.signature).to be_attached
    end
  end

  describe '#add_instructeur_to_all_groupes' do
    let(:new_instructeur_email) { 'bulk_new@gouv.fr' }

    before do
      allow(GroupeInstructeurMailer).to receive(:notify_added_instructeur_in_many_groupes)
        .and_return(double(deliver_later: true))
      allow(GroupeInstructeurMailer).to receive(:confirm_and_notify_added_instructeur_in_many_groupes)
        .and_return(double(deliver_later: true))
    end

    subject do
      post :add_instructeur_to_all_groupes,
        params: { procedure_id: procedure.id, emails: [new_instructeur_email] }
    end

    it 'adds the instructeur to all active groups' do
      subject
      instructeur = Instructeur.by_email(new_instructeur_email)
      expect(instructeur).to be_present
      procedure.groupe_instructeurs.active.each do |gi|
        expect(gi.instructeurs).to include(instructeur)
      end
      expect(flash[:notice]).to be_present
      expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
    end

    context 'with an invalid email' do
      let(:new_instructeur_email) { 'not-an-email' }

      it 'displays an error' do
        subject
        expect(flash[:alert]).to be_present
      end
    end
  end

  describe '#remove_instructeur_from_all_groupes' do
    let!(:instructeur_to_remove) { create(:instructeur) }
    let!(:other_instructeur) { create(:instructeur) }

    before do
      allow(GroupeInstructeurMailer).to receive(:notify_removed_instructeur_from_many_groupes)
        .and_return(double(deliver_later: true))
      procedure.groupe_instructeurs.active.each do |gi|
        gi.add_instructeurs(emails: [instructeur_to_remove.email, other_instructeur.email])
      end
    end

    subject do
      delete :remove_instructeur_from_all_groupes,
        params: { procedure_id: procedure.id, emails: [instructeur_to_remove.email] }
    end

    it 'removes the instructeur from all groups' do
      subject
      procedure.groupe_instructeurs.active.each do |gi|
        expect(gi.reload.instructeurs).not_to include(instructeur_to_remove)
      end
      expect(flash[:notice]).to be_present
      expect(response).to redirect_to(admin_procedure_groupe_instructeurs_path(procedure))
    end

    context 'when the instructeur is the only one in a group' do
      before do
        gi_1_2.instructeurs.where.not(id: instructeur_to_remove.id).each { gi_1_2.remove(_1) }
      end

      it 'skips the group where the instructeur is the last one and removes from others' do
        subject
        expect(gi_1_2.reload.instructeurs).to include(instructeur_to_remove)
        expect(gi_1_1.reload.instructeurs).not_to include(instructeur_to_remove)
        expect(flash[:alert]).to include(instructeur_to_remove.email)
        expect(flash[:notice]).to be_nil
      end
    end
  end

  describe '#bulk_route' do
    let!(:procedure) do
      create(:procedure,
             public_type_de_champs: [
               { type: :drop_down_list, libelle: 'Votre ville', options: ['Paris', 'Lyon', 'Marseille'] },
               { type: :text, libelle: 'Un champ texte' },
             ],
             administrateurs: [admin])
    end

    let!(:drop_down_tdc) { procedure.draft_revision.type_de_champs.first }
    let!(:dossier1) { create(:dossier, :en_construction, :with_populated_champs, procedure: procedure) }
    let!(:dossier2) { create(:dossier, :en_construction, :with_populated_champs, procedure: procedure) }
    let!(:dossier3) { create(:dossier, :accepte, :with_populated_champs, procedure: procedure) }

    before do
      dossier1.champ_data.first.update(value: 'Paris')
      dossier2.champ_data.first.update(value: 'Lyon')
      dossier3.champ_data.first.update(value: 'Marseille')
      post :create_simple_routing, params: { procedure_id: procedure.id, create_simple_routing: { stable_id: drop_down_tdc.stable_id } }
      post :bulk_route, params: { procedure_id: procedure.id }
    end

    it 'routes only dossiers en construction or en instruction' do
      expect(BulkRouteJob).to have_been_enqueued.with(procedure)
    end
  end

  describe '#preview_attestation_acceptation' do
    let(:procedure) { create(:procedure, :routee, :published, :for_individual, administrateurs: [admin]) }
    let(:groupe_instructeur) { procedure.defaut_groupe_instructeur }

    subject { get :preview_attestation_acceptation, params: { procedure_id: procedure.id, id: groupe_instructeur.id }, format: :pdf }

    context 'with v1 attestation template' do
      before do
        create(:attestation_template, procedure:, state: :published, kind: 'acceptation')
      end

      it 'returns a PDF' do
        subject
        expect(response).to have_http_status(:ok)
        expect(response.content_type).to include('application/pdf')
      end
    end

    context 'with v2 attestation template' do
      before do
        create(:attestation_template, :v2, procedure:, state: :published, kind: 'acceptation')
        allow(WeasyprintService).to receive(:generate_pdf).and_return('PDF_DATA')
      end

      it 'returns a PDF' do
        subject
        expect(response).to have_http_status(:ok)
        expect(WeasyprintService).to have_received(:generate_pdf)
      end
    end
  end
end
