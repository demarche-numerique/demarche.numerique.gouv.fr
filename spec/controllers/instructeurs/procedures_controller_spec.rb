# frozen_string_literal: true

describe Instructeurs::ProceduresController, type: :controller do
  describe "before_action: ensure_ownership!" do
    it "is present" do
      before_actions = Instructeurs::ProceduresController
        ._process_action_callbacks
        .filter { |process_action_callbacks| process_action_callbacks.kind == :before }
        .map(&:filter)

      expect(before_actions).to include(:ensure_ownership!)
    end
  end

  describe "ensure_ownership!" do
    let(:instructeur) { create(:instructeur) }

    before do
      @controller.params = @controller.params.merge(procedure_id: asked_procedure.id)
      expect(@controller).to receive(:current_instructeur).and_return(instructeur)
      allow(@controller).to receive(:redirect_to)

      @controller.send(:ensure_ownership!)
    end

    context "when a instructeur asks for its procedure" do
      let(:asked_procedure) { create(:procedure, instructeurs: [instructeur]) }

      it "does not redirects nor flash" do
        expect(@controller).not_to have_received(:redirect_to)
        expect(flash.alert).to eq(nil)
      end
    end

    context "when a instructeur asks for another procedure" do
      let(:asked_procedure) { create(:procedure) }

      it "redirects and flash" do
        expect(@controller).to have_received(:redirect_to).with(root_path)
        expect(flash.alert).to eq("Vous n’avez pas accès à cette démarche")
      end
    end
  end

  describe "#update_order_positions" do
    let(:instructeur) { instructeurs.default }
    let(:procedure) { procedures.individual }

    before do
      instructeur.user.update!(locale: 'en')
      sign_in(instructeur.user)
      patch :update_order_positions, params: { ordered_procedure_ids: [procedure.id] }
    end

    it "flashes the notice in the instructeur locale" do
      expect(flash.notice).to eq("The order of procedures has been updated.")
    end
  end

  describe "#index" do
    let(:instructeur) { create(:instructeur) }
    subject { get :index }

    describe 'tabs explanation' do
      render_views

      before do
        sign_in(instructeur.user)
        subject
      end

      it 'contains tabs explanation' do
        expect(response.body).to have_text('L’onglet « en cours » regroupe')
        expect(response.body).to have_text('L’onglet « en test » regroupe')
        expect(response.body).to have_text('L’onglet « terminée » regroupe')
        expect(response.body).not_to have_text('L’onglet « expirants » contient')
      end
    end

    context "when not logged" do
      before { subject }
      it { expect(response).to redirect_to(new_user_session_path) }
    end

    context "when logged in" do
      before { sign_in(instructeur.user) }

      it { expect(response).to have_http_status(:ok) }

      context "with procedures assigned" do
        let(:procedure_draft) { procedures.brouillon }
        let(:procedure_published) { procedures.individual }
        let(:procedure_closed) { procedures.close }
        let(:procedure_draft_discarded) { create(:procedure, :discarded) }
        let(:procedure_closed_discarded) { create(:procedure, :discarded) }
        let(:procedure_not_assigned) { create(:procedure) }

        before do
          [procedure_draft, procedure_published, procedure_closed, procedure_draft_discarded, procedure_closed_discarded].each do |p|
            instructeur.groupe_instructeurs << p.defaut_groupe_instructeur
          end
          subject
        end

        it 'assigns procedures visible to the instructeur' do
          expect(assigns(:all_procedures)).to match_array([procedure_draft, procedure_published, procedure_closed])
          expect(assigns(:procedures)).to match_array([procedure_published])
        end
      end

      context "with an unknown statut" do
        subject { get :index, params: { statut: 'unknown' } }

        let(:procedure_published) { procedures.individual }
        let(:procedure_draft) { procedures.brouillon }

        before do
          instructeur.groupe_instructeurs << procedure_published.defaut_groupe_instructeur
          instructeur.groupe_instructeurs << procedure_draft.defaut_groupe_instructeur
          subject
        end

        it 'falls back to the en-cours tab' do
          expect(response).to have_http_status(:ok)
          expect(assigns(:statut)).to eq('en-cours')
          expect(assigns(:procedures)).to match_array([procedure_published])
        end
      end
    end
  end

  describe "#counters" do
    let(:instructeur) { create(:instructeur) }
    subject { get :counters, format: :turbo_stream }

    context "when not logged in" do
      before { subject }
      it { expect(response).to redirect_to(new_user_session_path) }
    end

    context "when logged in" do
      before { sign_in(instructeur.user) }

      it { expect(response).to have_http_status(:ok) }

      context "with procedures and dossiers" do
        let(:procedure_published) { create(:procedure, :published) }
        let(:procedure_with_dossier) { create(:procedure, :published) }
        let(:procedure_draft) { create(:procedure) }
        let(:dossier_en_cours) do
          create(:dossier, :en_construction,
                 procedure: procedure_with_dossier,
                 groupe_instructeur: procedure_with_dossier.defaut_groupe_instructeur)
        end

        before do
          [procedure_published, procedure_with_dossier, procedure_draft].each_with_index do |procedure, idx|
            instructeur.groupe_instructeurs << procedure.defaut_groupe_instructeur

            # #counters expects #index have been run before, which create instructeurs_procedure
            create(:instructeurs_procedure, instructeur:, procedure:, position: idx + 1)
          end

          create(:dossier_notification, dossier: dossier_en_cours, instructeur:, notification_type: "dossier_modifie")
        end

        it 'assigns counters, notifications, default statut' do
          subject

          expect(assigns(:procedures)).to match_array([procedure_published, procedure_with_dossier])
          expect(assigns(:counters).groupes_instructeurs_ids).to match_array(instructeur.groupe_instructeurs.ids)

          expect(assigns(:procedure_ids_with_notifications)).to eq({ a_suivre: [procedure_with_dossier.id], suivis: [], traites: [] })
          expect(assigns(:notifications_counts_per_procedure)).to eq({ procedure_with_dossier.id => { "dossier_modifie" => 1 } })

          expect(assigns(:statut)).to eq('en-cours')
        end

        context "rendering the notifications disclosure" do
          render_views

          it "renders the collapsed disclosure button for a procedure with notifications" do
            subject

            # this page has no ambient procedure_id, so the button must build its
            # own target path from the procedure passed to the component
            expect(response.body).to include(%(id="notifications-button-#{procedure_with_dossier.id}"))
            expect(response.body).to include(%(action="/procedures/#{procedure_with_dossier.id}/display_notifications"))
            expect(response.body).to include('aria-expanded="false"')
            expect(response.body).to include('flex column')
          end
        end
      end

      context "with specific statut parameter" do
        subject { get :counters, params: { statut: 'brouillons' }, format: :turbo_stream }

        let(:procedure_draft) { create(:procedure) }
        let(:procedure_published) { create(:procedure, :published) }

        before do
          instructeur.groupe_instructeurs << procedure_draft.defaut_groupe_instructeur
          instructeur.groupe_instructeurs << procedure_published.defaut_groupe_instructeur
        end

        it 'uses the provided statut' do
          subject

          expect(assigns(:statut)).to eq('brouillons')

          expect(assigns(:procedures)).to match_array([procedure_draft])
        end
      end

      context "with an unknown statut" do
        subject { get :counters, params: { statut: 'unknown' }, format: :turbo_stream }

        let(:procedure_draft) { create(:procedure) }
        let(:procedure_published) { create(:procedure, :published) }

        before do
          [procedure_draft, procedure_published].each_with_index do |procedure, idx|
            instructeur.groupe_instructeurs << procedure.defaut_groupe_instructeur
            create(:instructeurs_procedure, instructeur:, procedure:, position: idx + 1)
          end
        end

        it 'falls back to the en-cours statut' do
          subject

          expect(response).to have_http_status(:ok)
          expect(assigns(:statut)).to eq('en-cours')
          expect(assigns(:procedures)).to match_array([procedure_published])
        end
      end
    end
  end

  describe "#display_notifications" do
    render_views

    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, :published, instructeurs: [instructeur]) }
    let(:dossier) do
      create(:dossier, :en_construction, procedure:, groupe_instructeur: procedure.defaut_groupe_instructeur)
    end

    before do
      create(:dossier_notification, dossier:, instructeur:, notification_type: "dossier_modifie")
      sign_in(instructeur.user)
    end

    context "when the panel is collapsed (display=false)" do
      before { get :display_notifications, params: { procedure_id: procedure.id, display: 'false' }, format: :turbo_stream }

      it "renders an accessible disclosure button placed before its panel" do
        expect(response).to have_http_status(:ok)

        button_pos = response.body.index(%(id="notifications-button-#{procedure.id}"))
        panel_pos = response.body.index(%(id="notifications-container-#{procedure.id}"))

        expect(button_pos).to be_present
        expect(panel_pos).to be_present
        # correctif #1: the button comes before the panel in the DOM
        expect(button_pos).to be < panel_pos
        # correctif #2: the toggle is a real <button> element, not a link
        expect(response.body).to match(%r{<button[^>]*id="notifications-button-#{procedure.id}"})
        # correctif #3: aria-expanded reflects the collapsed state
        expect(response.body).to include('aria-expanded="false"')
        # correctif #4 & #5: flex column wrapper + order-first on the panel
        expect(response.body).to include('flex column')
        expect(response.body).to include('order-first')
      end

      it "targets the procedure and submits the toggled display as a form field" do
        # procedure_id is a path segment; display travels as a hidden field so it
        # survives the GET form submit (the action query string would be dropped)
        expect(response.body).to include(%(action="/procedures/#{procedure.id}/display_notifications"))
        expect(response.body).to include('name="display" value="true"')
      end

      it "opts the form into Turbo so the GET submit applies the stream in place" do
        # Turbo Drive is disabled globally (Turbo.session.drive = false), so the
        # form must opt back in with data-turbo, and data-turbo-stream lets the GET
        # submit accept a Turbo Stream response instead of navigating away
        expect(response.body).to include('data-turbo="true"')
        expect(response.body).to include('data-turbo-stream="true"')
      end
    end

    context "when the panel is expanded (display=true)" do
      before { get :display_notifications, params: { procedure_id: procedure.id, display: 'true' }, format: :turbo_stream }

      it "sets aria-expanded to true on the button" do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('aria-expanded="true"')
      end

      it "counts the dossiers it names among those the session has seen" do
        expect(instructeur.user.user_sessions.sole.seen_dossiers_count).to eq(1)
      end
    end
  end

  describe "#show" do
    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, instructeurs: [instructeur]) }
    let!(:gi_2) { create(:groupe_instructeur, label: '2', procedure: procedure) }
    let!(:gi_3) { create(:groupe_instructeur, label: '3', procedure: procedure) }

    let(:statut) { 'a-suivre' }

    subject do
      get :show, params: { procedure_id: procedure.id, statut: statut }
    end

    describe 'tabs explanation' do
      render_views

      before do
        sign_in(instructeur.user)
        subject
      end

      it 'contains tabs explanation' do
        expect(response.body).to have_text('L’onglet « à suivre » contient')
        expect(response.body).to have_text('L’onglet « suivis par moi » contient')
        expect(response.body).to have_text('L’onglet « traités » contient')
        expect(response.body).to have_text('L’onglet « au total » contient')
        expect(response.body).to have_text('L’onglet « corbeille » contient')
        expect(response.body).to have_text('L’onglet « à archiver » contient')
        expect(response.body).to have_text('L’onglet « expirants » contient')
        expect(response.body).not_to have_text('L’onglet « terminée » regroupe')
      end
    end

    describe 'name of the dossiers table' do
      render_views

      let!(:dossier) { create(:dossier, :en_construction, procedure:) }

      before do
        sign_in(instructeur.user)
        subject
      end

      it 'names the table after the active tab' do
        expect(response.body).to have_css('table#table-dossiers[aria-label="Dossiers à suivre"]')
      end

      context 'on the tab of all the dossiers' do
        let(:statut) { 'tous' }

        it { expect(response.body).to have_css('table#table-dossiers[aria-label="Tous les dossiers"]') }
      end
    end

    describe 'access to groupes_instructeur' do
      render_views
      let(:procedure) { create(:procedure, instructeurs_self_management_enabled:, instructeurs: [instructeur]) }

      before do
        sign_in(instructeur.user)
        subject
      end

      context 'when instructeurs_self_management? is false' do
        let(:instructeurs_self_management_enabled) { false }
        it do
          expect(response.body).not_to have_link(href: admin_procedure_groupe_instructeurs_path(procedure))
          expect(response.body).not_to have_link(href: instructeur_groupes_path(procedure))
          expect(response.body).not_to have_link(href: instructeur_groupe_path(procedure, procedure.defaut_groupe_instructeur))
        end
      end

      context 'when instructeurs_self_management? is true' do
        let(:instructeurs_self_management_enabled) { true }
        it do
          expect(response.body).not_to have_link(href: admin_procedure_groupe_instructeurs_path(procedure))
          expect(response.body).to have_link(href: instructeur_groupes_path(procedure))
          expect(response.body).not_to have_link(href: instructeur_groupe_path(procedure, procedure.defaut_groupe_instructeur))
        end
      end

      context 'when instructeurs_self_management? is false but as owner of the procedure' do
        let(:instructeurs_self_management_enabled) { false }
        let(:administrateur) { create(:administrateur, user: instructeur.user) }
        let(:procedure) { create(:procedure, instructeurs_self_management_enabled:, administrateurs: [administrateur], instructeurs: [instructeur]) }
        it do
          expect(response.body).to have_link(href: admin_procedure_groupe_instructeurs_path(procedure))
          expect(response.body).not_to have_link(href: instructeur_groupes_path(procedure))
          expect(response.body).not_to have_link(href: instructeur_groupe_path(procedure, procedure.defaut_groupe_instructeur))
        end
      end
    end

    describe 'sva/svr decision column once the rule is disabled' do
      render_views
      before_all { seed "cases/sva" }

      let(:instructeur) { instructeurs.default }
      let(:procedure) { procedures.sva }
      let(:sva_svr_decision_on) { Date.tomorrow }
      let!(:dossier) { create(:dossier, :en_instruction, :with_individual, procedure:, sva_svr_decision_on:) }

      before do
        procedure.update_column(:sva_svr, procedure.sva_svr.merge('disabled_at' => '2026-10-07T14:30:00+02:00'))
        sign_in(instructeur.user)
        subject
      end

      it 'keeps the column while a dossier still waits for the rule' do
        expect(response.body).to have_css('th', text: 'Date décision SVA')
        expect(response.body).to have_css("tr#table-dossiers-row-#{dossier.id} .fr-badge", text: 'Demain')
      end

      it 'hides the send back button of a dossier the rule still decides' do
        expect(response.body).not_to include('Repasser en construction')
      end

      it 'tells the instructeurs new dossiers get no automatic decision' do
        expect(response.body).to have_css('.fr-alert--info', text: "Le SVA ne s’applique plus : aucune décision automatique pour les dossiers déposés à partir du 7 octobre 2026 à 14:30.")
      end

      context 'once no dossier waits for the rule any more' do
        let(:sva_svr_decision_on) { nil }

        it 'stops forcing the column into the list' do
          expect(response.body).to have_css("tr#table-dossiers-row-#{dossier.id}")
          expect(response.body).not_to have_css('th', text: 'Date décision SVA')
        end

        it 'drops the banner' do
          expect(response.body).not_to have_text('ne s’applique plus')
        end
      end
    end

    describe 'linked procedure column with pagination' do
      render_views

      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :dossier_link, libelle: 'Dossier lié' }], instructeurs: [instructeur]) }
      let(:column) { procedure.find_column(label: 'Dossier lié – Intitulé de la démarche') }
      let(:columns) { ['Dossier lié – N° dossier', 'Dossier lié – Date de dépôt du dossier', 'Dossier lié – Intitulé de la démarche', 'Dossier lié – Service porteur de la démarche'].map { procedure.find_column(label: it) } }
      let(:targets) { Array.new(3) { create(:procedure, service: create(:service)) } }
      let!(:dossiers) do
        targets.map.with_index(1) do |target, day|
          create(:dossier, :en_instruction, procedure:).tap { it.champ_data.first.update_columns(value: "4242#{day}", value_json: { procedure_title: target.libelle, procedure_agency: target.organisation_name, submitted_on: "2026-03-0#{day}" }) }
        end
      end

      before do
        sign_in(instructeur.user)
        instructeur.procedure_presentation_for_procedure_id(procedure.id).update!(displayed_columns: columns)
        subject
      end

      def rendered_rows = response.parsed_body.css('tr[id^="table-dossiers-row-"]')

      it 'keeps request count stable' do
        stub_const('Instructeurs::ProceduresController::ITEMS_PER_PAGE', 2)
        count_with_partial_page = count_queries { get :show, params: { procedure_id: procedure.id, statut: statut } }
        expect(rendered_rows.size).to eq(2)

        stub_const('Instructeurs::ProceduresController::ITEMS_PER_PAGE', 100)
        count_with_all = count_queries { get :show, params: { procedure_id: procedure.id, statut: statut } }
        expect(rendered_rows.size).to eq(dossiers.size)
        dossiers.zip(targets).each.with_index(1) do |(dossier, target), day|
          expect(response.body).to have_css("tr#table-dossiers-row-#{dossier.id}", text: /4242#{day}.*0#{day}\/03\/2026.*#{Regexp.escape(target.libelle)}.*#{Regexp.escape(target.service.nom)}/m)
        end

        expect(count_with_all).to eq(count_with_partial_page)
      end

      it 'does not query the observed procedures of an unlimited champ' do
        observed_ids_query = /SELECT DISTINCT.*procedure_title/
        expect(count_queries(matching: observed_ids_query) { column.options_for_dossiers(instructeur.dossiers) }).to eq(1)

        expect(count_queries(matching: observed_ids_query) { get :show, params: { procedure_id: procedure.id, statut: statut } }).to eq(0)
      end
    end

    context "when logged in, and belonging to gi_1, gi_2" do
      before do
        sign_in(instructeur.user)
        instructeur.groupe_instructeurs << gi_2
      end

      context 'when the procedure is discarded' do
        before do
          procedure.discard!
        end

        it { expect { subject }.to raise_error(ActiveRecord::RecordNotFound) }
      end

      context "without any dossier" do
        before { subject }

        it do
          expect(response).to have_http_status(:ok)
          expect(assigns(:procedure)).to eq(procedure)
        end
      end

      context "with dossiers listed" do
        before do
          create_list(:dossier, 2, :en_construction, procedure:)
          create(:dossier, :accepte, procedure:)
          subject
        end

        it "counts the rows of the page among the dossiers the session has seen" do
          expect(instructeur.user.user_sessions.sole.seen_dossiers_count).to eq(2)
        end
      end

      describe "displayed columns" do
        let!(:admin_instructeur) { create(:instructeur) }

        let!(:instructeur_assign_to) { create(:assign_to, procedure: procedure, instructeur: instructeur, groupe_instructeur: create(:groupe_instructeur)) }
        let!(:admin_assign_to) { create(:assign_to, procedure: procedure, instructeur: admin_instructeur, groupe_instructeur: create(:groupe_instructeur)) }
        let!(:instructeur_procedure_presentation) { create(:procedure_presentation, assign_to: instructeur_assign_to, displayed_columns: [state_column]) }
        let!(:admin_procedure_presentation) { create(:procedure_presentation, assign_to: admin_assign_to, displayed_columns: [state_column]) }

        let!(:state_column) { procedure.dossier_state_column }
        before { sign_in(instructeur.user) }

        context "when admin default presentation is not active" do
          before do
            procedure.update!(admin_default_procedure_presentation_active: false)
            subject
          end

          it "uses instructeur procedure_presentation displayed columns" do
            expect(assigns(:displayed_columns)).to eq(instructeur_procedure_presentation.displayed_columns)
          end
        end

        context "when admin default presentation is active and instructeur did not customize" do
          before do
            procedure.update!(
              admin_default_procedure_presentation_active: true,
              admin_default_procedure_presentation_id: admin_procedure_presentation.id
            )
            allow(instructeur_procedure_presentation).to receive(:customized).and_return(false)
            subject
          end

          it "uses admin default displayed columns" do
            expect(assigns(:displayed_columns)).to eq(admin_procedure_presentation.displayed_columns)
          end
        end

        context "when instructeur customized the presentation" do
          before do
            procedure.update!(
              admin_default_procedure_presentation_active: true,
              admin_default_procedure_presentation_id: admin_procedure_presentation.id
            )
            allow(instructeur_procedure_presentation).to receive(:customized).and_return(true)
            subject
          end

          it "uses instructeur displayed columns" do
            expect(assigns(:displayed_columns)).to eq(instructeur_procedure_presentation.displayed_columns)
          end
        end
      end

      context 'with a new dossier without follower' do
        let!(:new_unfollow_dossier) { create(:dossier, :en_instruction, procedure: procedure) }

        context do
          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([new_unfollow_dossier].map(&:id)) }
        end

        context 'with pagination' do
          let(:dossiers) { Array.new(26) { create(:dossier, :en_instruction, procedure: procedure) } }
          before do # warmup cache
            get :show, params: { procedure_id: procedure.id, statut: statut }
            dossiers
          end

          it 'keeps request count stable' do
            count_with_25, count_with_100 = 0, 0

            stub_const('Instructeurs::ProceduresController::ITEMS_PER_PAGE', 25)
            ActiveSupport::Notifications.subscribed(lambda { |*_args| count_with_25 += 1 }, "sql.active_record") do
              get :show, params: { procedure_id: procedure.id, statut: statut }
              expect(assigns(:projected_dossiers).size).to eq(25)
            end

            stub_const('Instructeurs::ProceduresController::ITEMS_PER_PAGE', 100)
            ActiveSupport::Notifications.subscribed(lambda { |*_args| count_with_100 += 1 }, "sql.active_record") do
              get :show, params: { procedure_id: procedure.id, statut: statut }
              expect(assigns(:projected_dossiers).size).to eq(dossiers.size + 1) # +1 due to let!(:new_unfollow_dossier)
            end

            expect(count_with_100).to eq(count_with_25)
          end
        end

        context 'with a dossier en contruction hidden by user' do
          let!(:hidden_dossier) { create(:dossier, :en_construction, groupe_instructeur: gi_2, hidden_by_user_at: 1.hour.ago) }
          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([new_unfollow_dossier].map(&:id)) }
        end

        context 'with a dossier en contruction not hidden by user' do
          let!(:en_construction_dossier) { create(:dossier, :en_construction, groupe_instructeur: gi_2) }
          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([new_unfollow_dossier, en_construction_dossier].map(&:id)) }
        end

        context 'and dossiers without follower on each of the others groups' do
          let!(:new_unfollow_dossier_on_gi_2) { create(:dossier, :en_instruction, groupe_instructeur: gi_2) }
          let!(:new_unfollow_dossier_on_gi_3) { create(:dossier, :en_instruction, groupe_instructeur: gi_3) }

          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([new_unfollow_dossier, new_unfollow_dossier_on_gi_2].map(&:id)) }
        end
      end

      context 'with a new dossier with a follower' do
        let(:statut) { 'suivis' }
        let!(:new_followed_dossier) { create(:dossier, :en_instruction, procedure: procedure, followers_instructeurs: [instructeur]) }

        context do
          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([new_followed_dossier].map(&:id)) }
        end

        context 'and dossier with a follower on each of the others groups' do
          let!(:new_follow_dossier_on_gi_2) { create(:dossier, :en_instruction, groupe_instructeur: gi_2, followers_instructeurs: [instructeur]) }
          let!(:new_follow_dossier_on_gi_3) { create(:dossier, :en_instruction, groupe_instructeur: gi_3, followers_instructeurs: [instructeur]) }

          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([new_followed_dossier, new_follow_dossier_on_gi_2].map(&:id)) }
        end
      end

      context 'with a termine dossier with a follower' do
        let(:statut) { 'traites' }
        let!(:termine_dossier) { create(:dossier, :accepte, procedure: procedure) }

        context do
          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([termine_dossier].map(&:id)) }
        end

        context 'and terminer dossiers on each of the others groups' do
          let!(:termine_dossier_on_gi_2) { create(:dossier, :accepte, groupe_instructeur: gi_2) }
          let!(:termine_dossier_on_gi_3) { create(:dossier, :accepte, groupe_instructeur: gi_3) }

          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([termine_dossier, termine_dossier_on_gi_2].map(&:id)) }
        end

        context 'with batch operations' do
          let!(:batch_operation) { create(:batch_operation, operation: :archiver, dossiers: [termine_dossier], instructeur: instructeur) }
          let!(:termine_dossier_2) { create(:dossier, :accepte, procedure: procedure) }
          let!(:batch_operation_2) { create(:batch_operation, operation: :archiver, dossiers: [termine_dossier_2], instructeur: instructeur) }

          before { subject }

          it { expect(assigns(:batch_operations)).to match_array([batch_operation, batch_operation_2]) }
        end

        context 'with a dossier in a groupe instructeur where current instructeur is not ' do
          let(:instructeur_2) { create(:instructeur) }
          let!(:termine_dossier) { create(:dossier, :accepte, procedure: procedure, groupe_instructeur: gi_3) }
          let!(:batch_operation) { create(:batch_operation, operation: :archiver, dossiers: [termine_dossier], instructeur: instructeur_2) }

          before { subject }

          it { expect(assigns(:batch_operations)).to eq([]) }
        end
      end

      context 'with an archived dossier' do
        let(:statut) { 'archives' }
        let!(:archived_dossier) { create(:dossier, :en_instruction, procedure: procedure, archived: true) }
        let!(:archived_dossier_deleted) { create(:dossier, :en_instruction, procedure: procedure, archived: true, hidden_by_administration_at: 2.days.ago) }

        context do
          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([archived_dossier].map(&:id)) }
        end

        context 'and terminer dossiers on each of the others groups' do
          let!(:archived_dossier_on_gi_2) { create(:dossier, :en_instruction, groupe_instructeur: gi_2, archived: true) }
          let!(:archived_dossier_on_gi_3) { create(:dossier, :en_instruction, groupe_instructeur: gi_3, archived: true) }

          before { subject }

          it { expect(assigns(:filtered_sorted_paginated_ids)).to match_array([archived_dossier, archived_dossier_on_gi_2].map(&:id)) }
        end
      end

      context 'with an expirants dossier' do
        let(:statut) { 'expirant' }
        let!(:expiring_dossier_termine_deleted) { create(:dossier, :accepte, procedure: procedure, processed_at: 175.days.ago, hidden_by_administration_at: 2.days.ago).tap(&:update_expired_at) }
        let!(:expiring_dossier_termine) { create(:dossier, :accepte, procedure: procedure, processed_at: 175.days.ago).tap(&:update_expired_at) }
        let!(:dossier_en_construction_not_expiring) { create(:dossier, :en_construction, procedure: procedure, en_construction_at: 175.days.ago).tap(&:update_expired_at) }

        before { subject }

        it 'only lists termine dossiers close to expiration (en_construction never expires)' do
          expect(assigns(:filtered_sorted_paginated_ids)).to match_array([expiring_dossier_termine].map(&:id))
        end
      end

      describe 'statut' do
        let!(:a_suivre_dossier) { travel_to(1.day.ago) { create(:dossier, :en_instruction, procedure: procedure) } }
        let!(:new_followed_dossier) { travel_to(2.days.ago) { create(:dossier, :en_instruction, procedure: procedure) } }
        let!(:termine_dossier) { travel_to(3.days.ago) { create(:dossier, :accepte, procedure: procedure) } }
        let!(:archived_dossier) { travel_to(4.days.ago) { create(:dossier, :en_instruction, procedure: procedure, archived: true) } }

        before do
          instructeur.followed_dossiers << new_followed_dossier
          subject
        end

        context 'when statut is empty' do
          let(:statut) { nil }

          it do
            expect(assigns(:filtered_sorted_paginated_ids)).to match_array([a_suivre_dossier].map(&:id))
            expect(assigns(:statut)).to eq('a-suivre')
          end
        end

        context 'when statut is a-suivre' do
          let(:statut) { 'a-suivre' }

          it do
            expect(assigns(:statut)).to eq('a-suivre')
            expect(assigns(:filtered_sorted_paginated_ids)).to match_array([a_suivre_dossier].map(&:id))
          end
        end

        context 'when statut is suivis' do
          let(:statut) { 'suivis' }

          it do
            expect(assigns(:statut)).to eq('suivis')
            expect(assigns(:filtered_sorted_paginated_ids)).to match_array([new_followed_dossier].map(&:id))
          end
        end

        context 'when statut is traites' do
          let(:statut) { 'traites' }

          it do
            expect(assigns(:statut)).to eq('traites')
            expect(assigns(:filtered_sorted_paginated_ids)).to match_array([termine_dossier].map(&:id))
          end
        end

        context 'when statut is tous' do
          let(:statut) { 'tous' }

          it do
            expect(assigns(:statut)).to eq('tous')
            expect(assigns(:filtered_sorted_paginated_ids)).to match_array([a_suivre_dossier, new_followed_dossier, termine_dossier].map(&:id))
          end
        end

        context 'when statut is archives' do
          let(:statut) { 'archives' }

          it do
            expect(assigns(:statut)).to eq('archives')
            expect(assigns(:filtered_sorted_paginated_ids)).to match_array([archived_dossier].map(&:id))
          end
        end
      end

      context 'when an error occurs in the DossierFilterService' do
        before { allow(DossierFilterService).to receive(:filtered_sorted_ids).and_raise(error) }

        shared_examples 'a filter the instructeur cannot get rid of' do
          it 'resets the display instead of leaving the tab broken' do
            expect_any_instance_of(ProcedurePresentation).to receive(:destroy_filters_for!)

            subject

            expect(response).to redirect_to(instructeur_procedure_path)
            expect(flash.alert).to include('Votre affichage a dû être réinitialisé')
          end
        end

        context 'because postgres rejects the filter' do
          let(:error) { ActiveRecord::StatementInvalid.new('PG::UndefinedFunction') }

          it_behaves_like 'a filter the instructeur cannot get rid of'
        end

        context 'because of anything else' do
          let(:error) { NoMethodError.new("undefined method 'beginning_of_day' for nil") }

          it_behaves_like 'a filter the instructeur cannot get rid of'
        end

        context 'because the query timed out, which says nothing about the filters' do
          let(:error) { ActiveRecord::QueryCanceled.new('PG::QueryCanceled') }

          it 'keeps them' do
            expect_any_instance_of(ProcedurePresentation).not_to receive(:destroy_filters_for!)

            expect { subject }.to raise_error(ActiveRecord::QueryCanceled)
          end
        end
      end

      context 'exports notification' do
        context 'without generated export' do
          before do
            create(:export, :pending, groupe_instructeurs: [gi_2])

            subject
          end

          it { expect(assigns(:has_export_notification)).to be(false) }
        end

        context 'with generated export' do
          render_views
          let(:exports_seen_at) { nil }

          before do
            create(:export, :generated, groupe_instructeurs: [gi_2], updated_at: 1.minute.ago)

            if exports_seen_at
              create(:instructeurs_procedure, instructeur:, procedure:, last_export_seen_at: exports_seen_at)
            end

            subject
          end

          context 'without instructeur_procedure record' do
            it { expect(assigns(:has_export_notification)).to be(true) }
          end

          context 'with last_export_seen_at in the past' do
            let(:exports_seen_at) { 1.hour.ago }
            it do
              expect(assigns(:has_export_notification)).to be(true)
              expect(response.body).to match(/Un nouvel export est prêt/)
            end

            it "anchors the badge to the exports list label" do
              link = Capybara.string(response.body).find("a[href='#{exports_instructeur_procedure_path(procedure)}']")
              expect(link).to have_css("span.relative", text: "Liste des exports")
              expect(link).to have_css("span.relative > span.notifications")
            end
          end

          context 'with last_export_seen_at after the last generated export' do
            let(:exports_seen_at) { 10.seconds.ago }
            it { expect(assigns(:has_export_notification)).to be(false) }
          end
        end
      end

      context 'export banner' do
        render_views
        let(:statut) { 'tous' }
        let!(:export) { create(:export, :pending, groupe_instructeurs: [gi_2], user_profile: instructeur) }

        before do
          instructeur.request_export!(export)
          subject
        end

        it 'renders the transverse banner instead of the contextual alert' do
          expect(response.body).to include('id="export-banner"')
          expect(response.body).to include('Votre dernier export est en cours de création.')
          expect(response.body).not_to include('last-export-alert')
        end
      end

      context 'dossier labels' do
        let(:procedure) { create(:procedure, :with_labels, instructeurs: [instructeur]) }
        let!(:dossier) { create(:dossier, :en_construction, procedure:, groupe_instructeur: gi_2) }
        let!(:dossier_2) { create(:dossier, :en_construction, procedure:, groupe_instructeur: gi_2) }
        let(:statut) { 'tous' }
        let(:label_id) { procedure.find_column(label: 'Labels') }
        # the instructeur belongs to several groupes of the procedure and the
        # controller resolves its AssignTo with an unordered find_by: create a
        # presentation on every AssignTo so the resolution order can't matter
        let!(:procedure_presentations) do
          AssignTo.joins(:groupe_instructeur)
            .where(instructeur:, groupe_instructeurs: { procedure_id: procedure.id })
            .map { ProcedurePresentation.create!(assign_to: it) }
        end
        render_views

        before do
          DossierLabel.create(dossier_id: dossier.id, label_id: dossier.procedure.labels.first.id)
          DossierLabel.create(dossier_id: dossier.id, label_id: dossier.procedure.labels.second.id)
          DossierLabel.create(dossier_id: dossier_2.id, label_id: dossier.procedure.labels.last.id)

          procedure_presentations.each { it.update(displayed_columns: [label_id.id]) }

          subject
        end

        it 'displays correctly labels in instructeur table' do
          expect(response.body).to include("Labels")
          expect(response.body).to have_selector('ul.fr-tags-group li span.fr-tag', text: 'À examiner')
          expect(response.body).to have_selector('ul.fr-tags-group li span.fr-tag', text: 'À relancer')
          expect(response.body).not_to have_selector('ul li span.fr-tag', text: 'Urgent')
          expect(response.body).to have_selector('span.fr-tag', text: 'Urgent')
        end
      end

      context 'when ProConnect is required' do
        before do
          procedure.update!(pro_connect_restriction: :instructeurs)
        end

        it 'redirects to pro_connect_required and sets a flash message' do
          subject

          expect(response).to redirect_to(pro_connect_required_path)
          expect(flash[:alert]).to eq(I18n.t('errors.messages.pro_connect.procedure_required'))
        end

        context "and the instructeur signed in with ProConnect" do
          before { sign_in(instructeur.user, login_method: :pro_connect) }

          it "does not redirect to sign_in" do
            subject

            expect(response).not_to redirect_to(new_user_session_path)
          end
        end
      end
    end

    describe 'caches statut and page query param' do
      let(:statut) { 'tous' }
      let(:page) { '1' }
      let!(:dossier) { create(:dossier, :accepte, procedure:) }
      before { sign_in(instructeur.user) }
      subject { get :show, params: { procedure_id: procedure.id, statut:, page: } }
      it 'changes cached value' do
        expect { subject }.to change { Cache::ProcedureDossierPagination.new(statut:, procedure_presentation: double(procedure:, instructeur:)).send(:read_cache) }
          .from({}).to(ids: [dossier.id], incoming_page: page)
      end
    end

    describe 'archived dossiers count calculation' do
      let(:statut) { 'tous' }
      let!(:en_instruction_dossier) { create(:dossier, :en_instruction, procedure: procedure) }
      let!(:archived_dossier_1) { create(:dossier, :en_instruction, procedure: procedure, archived: true) }
      let!(:archived_dossier_2) { create(:dossier, :accepte, procedure: procedure, archived: true) }
      let!(:archived_dossier_3) { create(:dossier, :en_instruction, procedure: procedure, archived: true, hidden_by_administration_at: 1.day.ago) }

      before do
        sign_in(instructeur.user)
      end

      it 'calculates archived dossiers count correctly when statut is tous' do
        subject

        expect(assigns(:archived_dossiers_count)).to eq(2)
      end

      context 'when there is a filter' do
        let(:filter) { FilteredColumn.new(column: procedure.find_column(label: "État du dossier"), filter: 'en_instruction') }

        let!(:procedure_presentation) do
          create(:procedure_presentation, assign_to: instructeur.assign_to.first, tous_filters: [filter])
        end

        it 'counts only the archived dossiers that match the filter' do
          subject

          expect(assigns(:archived_dossiers_count)).to eq(1)
        end
      end

      context 'when statut is not tous' do
        let(:statut) { 'a-suivre' }

        it 'sets archived dossiers count to 0' do
          subject

          expect(assigns(:archived_dossiers_count)).to eq(0)
        end
      end
    end
  end

  describe '#deleted_dossiers' do
    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, instructeurs: [instructeur]) }
    let(:deleted_dossier) { create(:deleted_dossier, procedure: procedure, state: :en_construction) }

    before do
      sign_in(instructeur.user)
      get :deleted_dossiers, params: { procedure_id: procedure.id }
    end

    it { expect(assigns(:deleted_dossiers)).to match_array([deleted_dossier]) }
  end

  describe '#update_email_notifications' do
    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, instructeurs: [instructeur]) }

    context "when logged in" do
      before { sign_in(instructeur.user) }

      context 'when the instructeur update its preferences' do
        let!(:instructeur_procedure) { create(:instructeurs_procedure, instructeur:, procedure:) }

        before do
          patch :update_email_notifications, params: {
            procedure_id: procedure.id,
            instructeurs_procedure: {
              id: instructeur_procedure.id,
              daily_email_summary: true,
              weekly_email_summary: false,
              instant_email_new_dossier: false,
              instant_email_new_message: false,
              instant_email_new_expert_avis: false,
            },
          }
        end

        it do
          instructeur_procedure.reload
          expect(instructeur_procedure.daily_email_summary).to eq(true)
          expect(instructeur_procedure.weekly_email_summary).to eq(false)
          expect(instructeur_procedure.instant_email_new_dossier).to eq(false)
          expect(instructeur_procedure.instant_email_new_message).to eq(false)
          expect(instructeur_procedure.instant_email_new_expert_avis).to eq(false)
        end
      end
    end
  end

  describe '#email_usagers' do
    let(:procedure) { create(:procedure) }

    subject do
      get :email_usagers, params: { procedure_id: procedure.id }
    end

    it { is_expected.to redirect_to(new_user_session_path) }

    context 'when authenticated' do
      before { sign_in(instructeur.user) }

      context 'the procedure is not routed (or not)' do
        let(:instructeur) { create(:instructeur) }
        let(:defaut_groupe_instructeur) { procedure.defaut_groupe_instructeur }
        let!(:dossier_in_group) { create(:dossier, :brouillon, procedure:, groupe_instructeur: defaut_groupe_instructeur) }
        let!(:dossier_without_groupe) { create(:dossier, :brouillon, procedure:, groupe_instructeur: nil) }
        before { defaut_groupe_instructeur.instructeurs << instructeur }

        it 'count brouillon per group and not in group' do
          is_expected.to have_http_status(200)
          expect(assigns(:dossiers_count_per_groupe_instructeur)).to match({ nil => 1, defaut_groupe_instructeur.id => 1 }) # only dossier_in_group
        end
      end

      context 'with previously sent messages' do
        render_views

        let(:procedure) { procedures.individual }
        let(:instructeur) { instructeurs.default }

        before do
          create(:bulk_message, procedure:, instructeur:, dossier_count: 1)
          create(:bulk_message, procedure:, instructeur:, dossier_count: 2)
        end

        it 'pluralizes the applicants in French' do
          is_expected.to have_http_status(200)
          expect(response.body).to include("ce message à 1 usager le", "ce message à 2 usagers le")
        end

        it 'pluralizes the applicants in English' do
          instructeur.user.update!(locale: 'en')

          is_expected.to have_http_status(200)
          expect(response.body).to include("this message to 1 applicant on", "this message to 2 applicants on")
        end
      end
    end
  end

  describe '#create_multiple_commentaire_for_brouillons' do
    let(:instructeur) { create(:instructeur) }
    let(:body) { "avant\napres" }
    let(:bulk_message) { BulkMessage.first }

    before do
      sign_in(instructeur.user)
      procedure
    end

    context 'when routing not enabled' do
      let(:procedure) { create(:procedure, :published, instructeurs: [instructeur], routing_enabled: false) }
      let!(:dossier) { create(:dossier, :brouillon, procedure:) }
      let!(:dossier_2) { create(:dossier, :brouillon, procedure:) }
      let!(:dossier_3) { create(:dossier, :brouillon, procedure:) }
      let!(:dossier_4) { create(:dossier, :brouillon, procedure:) }

      it "creates commentaires for all dossiers, dossier.groupe_instructeur does not matter" do
        expect do
            post :create_multiple_commentaire_for_brouillons,
              params: {
                procedure_id: procedure.id,
                bulk_message: { body: body },
              }
          end.to change { Commentaire.count }.by(4)
        [dossier, dossier_2, dossier_3, dossier_4].each do |any_dossier|
          expect(any_dossier.commentaires.first.body).to eq("avant\napres")
        end
      end
    end

    context 'when routing_enabled' do
      let!(:procedure) { create(:procedure, :published, instructeurs: [instructeur]) }

      let!(:gi_p1_2) { create(:groupe_instructeur, label: '2', procedure: procedure) }
      let!(:gi_p1_1) { create(:groupe_instructeur, label: '1', procedure: procedure, instructeurs: [instructeur]) }
      let!(:dossier) { create(:dossier, state: "brouillon", procedure: procedure, groupe_instructeur: gi_p1_1) }
      let!(:dossier_2) { create(:dossier, state: "brouillon", procedure: procedure, groupe_instructeur: gi_p1_1) }
      let!(:dossier_3) { create(:dossier, state: "brouillon", procedure: procedure, groupe_instructeur: gi_p1_2) }
      let!(:dossier_4) { create(:dossier, state: "brouillon", procedure: procedure, groupe_instructeur: nil) }

      context 'when groupe instructeur id is specified' do
        subject do
          post :create_multiple_commentaire_for_brouillons,
                params: {
                  procedure_id: procedure.id,
                  bulk_message: {
                    body: body,
                    groupe_instructeur_ids: { gi_p1_1.id => true, gi_p1_2.id => false },
                  },
                }
        end
        it "creates a Bulk Message for given group_instructeur_ids" do
          expect { subject }.to change { Commentaire.count }.by(2)
          expect(dossier.commentaires.first.body).to eq(body)
          expect(dossier_2.commentaires.first.body).to eq(body)
          expect(dossier_3.commentaires.count).to eq(0)
          expect(dossier_4.commentaires.count).to eq(0)
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("Tous les messages ont été envoyés avec succès")
          expect(response).to redirect_to instructeur_procedure_path(procedure)
        end
      end

      context 'when instructeur forges a request targeting a group they do not belong to (IDOR)' do
        subject do
          post :create_multiple_commentaire_for_brouillons,
                params: {
                  procedure_id: procedure.id,
                  bulk_message: {
                    body: body,
                    groupe_instructeur_ids: { gi_p1_2.id => true },
                  },
                }
        end

        it "does not send messages to dossiers in the unauthorized group" do
          expect { subject }.not_to change { Commentaire.count }
          expect(dossier_3.commentaires.count).to eq(0)
        end
      end

      context 'when without_group is specified' do
        subject do
          post :create_multiple_commentaire_for_brouillons,
          params: {
            procedure_id: procedure.id,
            bulk_message: {
              body: body,
              groupe_instructeur_ids: {},
              without_group: "1",
            },
          }
        end
        it "creates a Bulk Message for dossier without group_instructeur_ids" do
          expect { subject }.to change { Commentaire.count }.by(1)
          expect(dossier.commentaires.count).to eq(0)
          expect(dossier_2.commentaires.count).to eq(0)
          expect(dossier_3.commentaires.count).to eq(0)
          expect(dossier_4.commentaires.first.body).to eq(body)
          expect(flash.notice).to be_present
          expect(flash.notice).to eq("Tous les messages ont été envoyés avec succès")
          expect(response).to redirect_to instructeur_procedure_path(procedure)
        end
      end
    end
  end

  describe '#download_export' do
    let(:instructeur) { create(:instructeur) }
    let!(:procedure) { create(:procedure) }
    let!(:assign_to) { create(:assign_to, instructeur: instructeur, groupe_instructeur: build(:groupe_instructeur, procedure: procedure), manager: manager) }
    let!(:gi_0) { assign_to.groupe_instructeur }
    let!(:gi_1) { create(:groupe_instructeur, label: 'gi_1', procedure: procedure, instructeurs: [instructeur]) }
    let(:manager) { false }
    before { sign_in(instructeur.user) }

    subject do
      get :download_export, params: { export_format: :csv, procedure_id: procedure.id }
    end

    context 'when no export format is given' do
      subject { get :download_export, params: { procedure_id: procedure.id } }

      it 'redirects with an alert instead of failing (RAILS-JZW)' do
        is_expected.to redirect_to(exports_instructeur_procedure_url(procedure))
        expect(flash.alert).to be_present
      end
    end

    context 'when the export does not exist' do
      it 'redirects without a flash notice' do
        is_expected.to redirect_to(exports_instructeur_procedure_url(procedure))
        expect(flash.notice).to be_nil
      end

      it { expect { subject }.to change { Export.where(user_profile: instructeur).count }.by(1) }

      it 'shows the requested export after the banner was closed' do
        instructeur.dismiss_export_banner!(0)
        subject
        expect(instructeur.reload.export_for_banner(pro_connect: false)).to eq(Export.find_by(user_profile: instructeur))
      end

      context 'with an export template' do
        let(:export_template) { create(:export_template, groupe_instructeur: gi_0) }
        subject do
          get :download_export, params: { export_template_id: export_template.id, procedure_id: procedure.id }
        end

        it 'redirects without a flash notice' do
          is_expected.to redirect_to(exports_instructeur_procedure_url(procedure))
          expect(flash.notice).to be_nil
        end
      end
    end

    context 'when the export is not ready' do
      let!(:export) { create(:export, groupe_instructeurs: [gi_1]) }

      it 'redirects without a flash notice' do
        is_expected.to redirect_to(exports_instructeur_procedure_url(procedure))
        expect(flash.notice).to be_nil
      end

      it 'shows the reused pending export after the banner was closed' do
        instructeur.dismiss_export_banner!(0)
        expect { subject }.not_to change { Export.where(user_profile: instructeur).count }
        expect(instructeur.reload.export_for_banner(pro_connect: false)).to eq(export)
      end
    end

    context 'when the export is ready' do
      let(:export) { create(:export, groupe_instructeurs: [gi_1, gi_0], job_status: 'generated') }

      before do
        export.file.attach(io: StringIO.new('export'), filename: 'file.csv')
      end

      it 'displays the download link' do
        subject
        expect(response.headers['Location']).to start_with("http://test.host/rails/active_storage/disk")
      end

      it 'shows the reused ready export after the banner was closed' do
        instructeur.dismiss_export_banner!(0)
        expect { subject }.not_to change { Export.where(user_profile: instructeur).count }
        expect(instructeur.reload.export_for_banner(pro_connect: false)).to eq(export)
      end
    end

    context 'when another export is ready' do
      let(:export) { create(:export, groupe_instructeurs: [gi_0]) }

      before do
        export.file.attach(io: StringIO.new('export'), filename: 'file.csv')
      end

      it 'redirects without a flash notice' do
        is_expected.to redirect_to(exports_instructeur_procedure_url(procedure))
        expect(flash.notice).to be_nil
      end
    end

    context 'when the turbo_stream format is used' do
      render_views

      before do
        post :download_export,
          params: { export_format: :csv, procedure_id: procedure.id, statut: 'traites' },
          format: :turbo_stream
      end

      it 'responds in the correct format' do
        expect(response.media_type).to eq('text/vnd.turbo-stream.html')
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('target="export-banner"')
        expect(response.body).to include(polling_instructeur_export_banner_path)
      end

      it 'moves the focus to the banner' do
        expect(response.body).to include('turbo-stream action="focus" target="export-banner"')
      end
    end

    context 'when an export_template_id from another procedure is supplied' do
      let(:other_procedure) { create(:procedure) }
      let(:other_groupe_instructeur) { create(:groupe_instructeur, procedure: other_procedure) }
      let(:other_export_template) do
        create(:export_template, kind: 'csv', groupe_instructeur: other_groupe_instructeur)
      end
      let!(:other_export) do
        export = create(:export,
          groupe_instructeurs: [other_groupe_instructeur],
          export_template: other_export_template,
          format: Export.formats.fetch(:csv),
          job_status: 'generated')
        export.file.attach(io: StringIO.new('other procedure export'), filename: 'other.csv')
        export
      end

      subject do
        get :download_export, params: { procedure_id: procedure.id, export_template_id: other_export_template.id }
      end

      it 'does not resolve the export template to one bound to a procedure the instructeur cannot access' do
        expect { subject }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    context 'when logged in through super admin' do
      let(:manager) { true }
      it { is_expected.to have_http_status(:forbidden) }
    end
  end

  describe '#export_templates' do
    render_views

    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure) }
    let(:groupe_instructeur) { create(:groupe_instructeur, procedure: procedure) }
    let!(:export_template) { create(:export_template, name: "My Template", groupe_instructeur: groupe_instructeur) }

    before do
      sign_in(instructeur.user)
      create(:assign_to, instructeur: instructeur, groupe_instructeur: groupe_instructeur)
    end

    it 'displays export templates' do
      get :export_templates, params: { procedure_id: procedure.id }

      expect(response).to have_http_status(:success)
      expect(response.body).to include("My Template")
    end
  end

  describe '#exports' do
    let(:instructeur) { create(:instructeur) }
    let!(:procedure) { create(:procedure) }
    let!(:assign_to) { create(:assign_to, instructeur: instructeur, groupe_instructeur: build(:groupe_instructeur, procedure: procedure), manager: manager) }
    let!(:gi_0) { assign_to.groupe_instructeur }
    let!(:gi_1) { create(:groupe_instructeur, label: 'gi_1', procedure: procedure, instructeurs: [instructeur]) }
    let(:manager) { false }
    before { sign_in(instructeur.user) }

    subject do
      get :exports, params: { procedure_id: procedure.id }
    end

    context 'when there is one export in the instructeurs group' do
      let!(:export) { create(:export, groupe_instructeurs: [gi_1]) }
      it 'retrieves the export' do
        subject
        expect(assigns(:exports)).to eq([export])
      end
    end

    context 'when there is one export in another instructeurs group' do
      let!(:instructeur_2) { create(:instructeur) }
      let!(:gi_2) { create(:groupe_instructeur, label: 'gi_2', procedure: procedure, instructeurs: [instructeur_2]) }
      let!(:export) { create(:export, groupe_instructeurs: [gi_2]) }
      it 'does not retrieved the export' do
        subject
        expect(assigns(:exports)).to eq([])
      end
    end

    context 'when logged in through super admin' do
      let(:manager) { true }
      it { is_expected.to have_http_status(:forbidden) }
    end

    it 'records last_export_seen_at on the instructeur_procedure' do
      freeze_time do
        subject
        expect(InstructeursProcedure.find_by(instructeur:, procedure:).last_export_seen_at).to eq(Time.current)
      end
    end
  end

  describe '#preview' do
    render_views

    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, public_type_de_champs: [type: :text, libelle: "Premier champ"]) }

    before do
      sign_in(instructeur.user)
      create(:groupe_instructeur, procedure:, instructeurs: [instructeur])
    end

    it 'displays preview' do
      get :apercu, params: { procedure_id: procedure.id }

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Premier champ")
      expect(response.body).not_to include("Déposer")
    end
  end

  describe '#select_procedure' do
    let(:instructeur) { create(:instructeur) }

    before do
      sign_in(instructeur.user)
    end

    context 'when procedure_id is present' do
      let(:procedure) { create(:procedure) }

      it 'redirects to the procedure path' do
        puts "procedure.id: #{procedure.id}"
        get :select_procedure, params: { procedure_id: procedure.id }

        expect(response).to redirect_to(instructeur_procedure_path(procedure_id: procedure.id))
      end
    end

    context 'when procedure_id is not present' do
      it 'redirects to procedures index' do
        get :select_procedure

        expect(response).to redirect_to(instructeur_procedures_path)
      end
    end

    context 'when procedure_id is empty string' do
      it 'redirects to procedures index' do
        get :select_procedure, params: { procedure_id: '' }

        expect(response).to redirect_to(instructeur_procedures_path)
      end
    end

    context 'when procedure_id is nil' do
      it 'redirects to procedures index' do
        get :select_procedure, params: { procedure_id: nil }

        expect(response).to redirect_to(instructeur_procedures_path)
      end
    end
  end

  describe '#history' do
    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, :published) }

    before do
      sign_in(instructeur.user)
      create(:groupe_instructeur, procedure: procedure, instructeurs: [instructeur])
      procedure.revisions.update_all(published_at: nil)
    end

    context 'when there are no published revisions' do
      before do
        get :history, params: { procedure_id: procedure.id }
      end

      it 'assigns an empty revisions array' do
        expect(assigns(:revisions)).to be_empty
      end

      it 'creates an instructeur_procedure record if it does not exist' do
        expect(assigns(:instructeur_procedure)).to be_present
        expect(assigns(:instructeur_procedure).instructeur).to eq(instructeur)
        expect(assigns(:instructeur_procedure).procedure).to eq(procedure)
      end
    end

    context 'when there is only one published revision' do
      let!(:revision) { create(:procedure_revision, procedure: procedure, published_at: 1.day.ago) }

      before do
        procedure.update(published_revision_id: revision.id)
        get :history, params: { procedure_id: procedure.id }
      end

      it 'assigns a revisions array with one revision' do
        expect(assigns(:revisions).length).to eq(1)
        expect(assigns(:revisions).first).to eq(revision)
      end

      it 'updates the last_revision_seen_id in instructeur_procedure' do
        expect(assigns(:instructeur_procedure).last_revision_seen_id).to eq(revision.id)
      end
    end

    context 'when there are two published revisions' do
      let!(:old_revision) { create(:procedure_revision, procedure: procedure, published_at: 2.days.ago) }
      let!(:new_revision) { create(:procedure_revision, procedure: procedure, published_at: 1.day.ago) }

      before do
        procedure.update(published_revision_id: new_revision.id)
        get :history, params: { procedure_id: procedure.id }
      end

      it 'assigns a revisions array with both revisions' do
        expect(assigns(:revisions).length).to eq(2)
      end

      it 'orders revisions with the most recent first' do
        revisions = assigns(:revisions)
        expect(revisions[0]).to eq(new_revision)
        expect(revisions[1]).to eq(old_revision)
      end
    end

    context 'when there are multiple published revisions' do
      let!(:oldest_revision) { create(:procedure_revision, procedure: procedure, published_at: 4.days.ago) }
      let!(:middle_revision) { create(:procedure_revision, procedure: procedure, published_at: 3.days.ago) }
      let!(:recent_revision) { create(:procedure_revision, procedure: procedure, published_at: 2.days.ago) }
      let!(:newest_revision) { create(:procedure_revision, procedure: procedure, published_at: 1.day.ago) }

      before do
        procedure.update(published_revision_id: newest_revision.id)
        get :history, params: { procedure_id: procedure.id }
      end

      it 'assigns a revisions array with all published revisions' do
        expect(assigns(:revisions).length).to eq(4)
      end

      it 'orders revisions with the most recent first' do
        revisions = assigns(:revisions)
        expect(revisions[0]).to eq(newest_revision)
        expect(revisions[1]).to eq(recent_revision)
        expect(revisions[2]).to eq(middle_revision)
        expect(revisions[3]).to eq(oldest_revision)
      end
    end

    context 'when there are published and unpublished revisions' do
      let!(:published_old) { create(:procedure_revision, procedure: procedure, published_at: 3.days.ago) }
      let!(:unpublished) { create(:procedure_revision, procedure: procedure, published_at: nil) }
      let!(:published_new) { create(:procedure_revision, procedure: procedure, published_at: 1.day.ago) }

      before do
        procedure.update(published_revision_id: published_new.id)
        get :history, params: { procedure_id: procedure.id }
      end

      it 'only includes published revisions' do
        revisions = assigns(:revisions)
        expect(revisions.length).to eq(2)
        expect(revisions).to include(published_new)
        expect(revisions).to include(published_old)
        expect(revisions).not_to include(unpublished)
      end
    end

    context 'when instructeur_procedure does not exist' do
      let!(:revision) { create(:procedure_revision, procedure: procedure, published_at: 1.day.ago) }

      before do
        procedure.update(published_revision_id: revision.id)
        # Make sure no instructeur_procedure exists
        InstructeursProcedure.where(instructeur: instructeur, procedure: procedure).destroy_all

        get :history, params: { procedure_id: procedure.id }
      end

      it 'creates a new instructeur_procedure record' do
        expect(assigns(:instructeur_procedure)).to be_present
        expect(assigns(:instructeur_procedure).instructeur).to eq(instructeur)
        expect(assigns(:instructeur_procedure).procedure).to eq(procedure)
        expect(assigns(:instructeur_procedure).last_revision_seen_id).to eq(revision.id)
      end
    end
  end

  describe '#order_positions' do
    render_views

    before { sign_in(instructeurs.default.user) }

    it 'renders the page title as the only h1' do
      get :order_positions
      expect(response.body).to have_css("h1", count: 1)
      expect(response.body).to have_css("h1.fr-h3", text: /Personnaliser l’ordre des \d+ démarches/)
    end
  end

  describe '#mark_latest_revision_as_seen' do
    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, :published) }

    before do
      sign_in(instructeur.user)
      create(:groupe_instructeur, procedure: procedure, instructeurs: [instructeur])
      create(:instructeurs_procedure, instructeur: instructeur, procedure: procedure, last_revision_seen_id: nil)
    end

    context 'when there is no published revision' do
      before do
        procedure.revisions.update_all(published_at: nil)
        procedure.update(published_revision_id: nil)
        get :history, params: { procedure_id: procedure.id }
      end

      it 'does not update last_revision_seen_id' do
        expect(assigns(:instructeur_procedure).last_revision_seen_id).to be_nil
      end
    end

    context 'when there is a published revision' do
      let!(:revision) { create(:procedure_revision, procedure: procedure, published_at: 1.day.ago) }

      before do
        procedure.update(published_revision_id: revision.id)
      end

      it 'updates last_revision_seen_id when viewing history page' do
        get :history, params: { procedure_id: procedure.id }

        expect(assigns(:instructeur_procedure).last_revision_seen_id).to eq(revision.id)
      end

      context 'when already seen the latest revision' do
        before do
          instructeur_procedure = InstructeursProcedure.find_by(instructeur: instructeur, procedure: procedure)
          instructeur_procedure.update(last_revision_seen_id: revision.id)

          get :history, params: { procedure_id: procedure.id }
        end

        it 'does not change last_revision_seen_id' do
          expect(assigns(:instructeur_procedure).last_revision_seen_id).to eq(revision.id)
        end
      end

      context 'when a new revision is published' do
        let!(:new_revision) { create(:procedure_revision, procedure: procedure, published_at: 1.hour.ago) }

        before do
          instructeur_procedure = InstructeursProcedure.find_by(instructeur: instructeur, procedure: procedure)
          instructeur_procedure.update(last_revision_seen_id: revision.id)

          procedure.update(published_revision_id: new_revision.id)
          get :history, params: { procedure_id: procedure.id }
        end

        it 'updates last_revision_seen_id to the latest published revision' do
          expect(assigns(:instructeur_procedure).last_revision_seen_id).to eq(new_revision.id)
        end
      end
    end
  end

  describe 'heading levels' do
    render_views

    before { sign_in(instructeurs.default.user) }

    {
      show: 'Suivi des dossiers',
      administrateurs: 'Administrateurs de la démarche',
      email_usagers: 'Contacter les usagers',
      export_templates: 'Modèles d’export',
      exports: 'Exports',
      history: 'Historique des modifications du formulaire',
      notification_preferences: 'Gestion des notifications',
      deleted_dossiers: 'Historique des dossiers supprimés',
      stats: 'Statistiques de la démarche',
    }.each do |action, title|
      it "titles the #{action} page with a h2 under the procedure h1" do
        get action, params: { procedure_id: procedures.individual.id }
        expect(response.body).to have_selector('main h1', count: 1)
        expect(response.body).to have_selector('main h2', text: title)
      end
    end

    [:email_usagers, :history, :stats].each do |action|
      it "nests the #{action} page subsections under its h2" do
        get action, params: { procedure_id: procedures.individual.id }
        expect(response.body).to have_selector('main h2', count: 1)
      end
    end

    it 'titles the stats callouts with h3' do
      get :stats, params: { procedure_id: procedures.individual.id }
      expect(response.body).to have_selector('main h3.fr-callout__title', minimum: 4)
    end
  end
end
