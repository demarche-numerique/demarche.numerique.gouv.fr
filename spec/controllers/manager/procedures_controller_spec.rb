# frozen_string_literal: true

describe Manager::ProceduresController, type: :controller do
  let(:super_admin) { create :super_admin }
  let(:administrateur) { create(:administrateur, email: super_admin.email) }
  let(:autre_administrateur) { administrateurs.default }
  before { sign_in super_admin }

  describe '#whitelist' do
    let(:procedure) { create(:procedure) }

    before do
      post :whitelist, params: { id: procedure.id }
      procedure.reload
    end

    it { expect(procedure.whitelisted?).to be_truthy }
  end

  describe '#hide_as_template' do
    let(:procedure) { create(:procedure) }

    before do
      post :hide_as_template, params: { id: procedure.id }
      procedure.reload
    end

    it { expect(procedure.hidden_as_template?).to be_truthy }
  end

  describe '#unhide_as_template' do
    let(:procedure) { create(:procedure) }

    before do
      post :unhide_as_template, params: { id: procedure.id }
      procedure.reload
    end

    it { expect(procedure.hidden_as_template?).to be_falsey }
  end

  describe '#update' do
    let(:procedure) { procedures.brouillon }

    it 'requires FranceConnect+ from the applicants' do
      patch :update, params: { id: procedure.id, procedure: { france_connect_plus_required: '1' } }

      expect(procedure.reload).to be_france_connect_plus_required
    end

    it 'refuses it on a procedure restricted to ProConnect users' do
      procedure.update!(pro_connect_restriction: :all)

      patch :update, params: { id: procedure.id, procedure: { france_connect_plus_required: '1' } }

      expect(procedure.reload).not_to be_france_connect_plus_required
    end
  end

  describe '#show' do
    render_views

    let(:procedure) { create(:procedure, :published, email_depose: build(:email_depose), public_type_de_champs: [{ type: :repetition, children: [{ type: :text, libelle: 'sub type de champ' }] }]) }

    before do
      get :show, params: { id: procedure.id }
    end

    it do
      expect(response.body).to include('sub type de champ')
      expect(response.body).to include('bonne réception de votre dossier')
      expect(response.body).to include('Hidden At As Template')
      expect(response.body).to include('Pro Connect Restriction')
      expect(response.body).to include('Pro Connect For Moral Procedure')
      expect(response.body).to include('Robots Indexable')
    end

    it 'links to the access grant confirmation page' do
      expect(response.body).to include(add_administrateur_and_instructeur_edit_manager_procedure_path(procedure))
    end

    context 'when sorting a has_many sub-table by an association column' do
      let(:procedure) { create(:procedure, administrateurs: [administrateur]) }

      before do
        get :show, params: { id: procedure.id, administrateurs: { order: 'procedures', direction: 'asc' } }
      end

      it { expect(response).to have_http_status(:ok) }
    end

    context 'with a cadre juridique and a deliberation' do
      let(:procedure) do
        create(:procedure,
          cadre_juridique: 'https://www.legifrance.gouv.fr/loi-de-la-demarche',
          deliberation: fixture_file_upload('spec/fixtures/files/piece_justificative_0.pdf', 'application/pdf'))
      end

      it 'displays them' do
        expect(response.body).to include('https://www.legifrance.gouv.fr/loi-de-la-demarche')
        expect(response.body).to include('piece_justificative_0.pdf')
      end
    end
  end

  describe '#referentiel' do
    render_views

    let(:procedure) do
      create(:procedure, :published, public_type_de_champs: [
        { type: :text, libelle: 'Nom' },
        { type: :referentiel, libelle: 'Bâtiment', referentiel: build(:api_referentiel, :exact_match) },
      ])
    end
    let(:stable_id) { procedure.published_revision.public_type_de_champs.find(&:referentiel?).stable_id }

    it 'is linked from the procedure page' do
      get :show, params: { id: procedure.id }

      expect(response.body).to include(referentiel_manager_procedure_path(procedure, stable_id:))
    end

    it 'shows the configuration of the published field' do
      get :referentiel, params: { id: procedure.id, stable_id: }

      expect(response.body).to include('Correspondance exacte')
    end

    it 'shows the draft when asked' do
      procedure.draft_revision.find_and_ensure_exclusive_use(stable_id).update!(libelle: 'Bâtiment du brouillon')

      get :referentiel, params: { id: procedure.id, stable_id:, revision: 'draft' }

      expect(response.body).to include('Bâtiment du brouillon')
    end

    it 'does not link a draft-only field to the published version' do
      draft_only = procedure.draft_revision.add_type_de_champ(type_champ: :referentiel, libelle: 'Nouveau bâtiment')

      get :referentiel, params: { id: procedure.id, stable_id: draft_only.stable_id, revision: 'draft' }

      expect(response.body).to include('Nouveau bâtiment')
      expect(response.body).not_to include('Voir la version publiée')
    end

    it 'shows the draft of a procedure that was never published only when asked' do
      brouillon = create(:procedure, public_type_de_champs: [{ type: :referentiel, libelle: 'Bâtiment' }])
      stable_id = brouillon.draft_revision.public_type_de_champs.sole.stable_id

      expect { get :referentiel, params: { id: brouillon.id, stable_id: } }.to raise_error(ActiveRecord::RecordNotFound)

      get :referentiel, params: { id: brouillon.id, stable_id:, revision: 'draft' }
      expect(response.body).to include('Brouillon')
    end

    it 'refuses a field that is not a referentiel' do
      text_stable_id = procedure.published_revision.public_type_de_champs.find { it.libelle == 'Nom' }.stable_id

      expect { get :referentiel, params: { id: procedure.id, stable_id: text_stable_id } }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe '#discard' do
    let(:dossier) { create(:dossier, :accepte) }
    let(:procedure) { dossier.procedure }

    before do
      post :discard, params: { id: procedure.id }
      procedure.reload
      dossier.reload
    end

    it do
      expect(procedure.discarded?).to be_truthy
      expect(dossier.hidden_by_administration?).to be_truthy
    end
  end

  describe '#restore' do
    let(:dossier) { create(:dossier, :accepte, :with_individual) }
    let(:procedure) { dossier.procedure }

    before do
      procedure.discard_and_keep_track!(super_admin)

      post :restore, params: { id: procedure.id }
      procedure.reload
    end

    it do
      expect(procedure.kept?).to be_truthy
      expect(dossier.hidden_by_administration?).to be_falsey
    end
  end

  describe '#index' do
    render_views

    context 'sort by dossiers' do
      let!(:procedure_1) { create(:procedure, libelle: 'Procédure 1', estimated_dossiers_count: 111) }
      let!(:procedure_2) { create(:procedure, libelle: 'Procédure 2', estimated_dossiers_count: 222) }

      before do
        get :index, params: { procedure: { direction: :asc, order: :estimated_dossiers_count } }
      end

      it "orders procedures by estimated_dossiers_count" do
        expect(response.body.index("Procédure 1"))
          .to be < response.body.index("Procédure 2")
      end
    end

    # Administrate construit une clause LIKE par attribut cherchable : un attribut
    # qui n'est plus une colonne fait planter n'importe quelle recherche.
    context 'search' do
      let(:suffix) { SecureRandom.hex(4) }
      let!(:procedure) { create(:procedure, administrateur:, libelle: "Demande de badge cachalot#{suffix}") }

      before { get :index, params: { search: "cachalot#{suffix}" } }

      # Une ligne du tableau Administrate porte un unique data-url vers la ressource.
      it { expect(response.body.scan(%r{data-url=/manager/procedures/#{procedure.id}\b}).size).to eq(1) }
    end

    context 'pagination' do
      before { get :index, params: { per_page: 1 } }

      it 'links to the next page with the counted paginator' do
        expect(response.body).to have_link('Suivant', href: manager_procedures_path(per_page: 1, _page: 2))
        expect(response.body).to have_link('Dernier')
      end
    end
  end

  describe '#change_piece_justificative_template' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative }]) }
    let(:other_procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative }]) }
    let(:other_type_de_champ) { other_procedure.draft_revision.type_de_champs.first }
    let(:upload) do
      Rack::Test::UploadedFile.new(
        Rails.root.join("spec/fixtures/files/RIB.pdf"),
        "application/pdf"
      )
    end

    subject(:cross_procedure_request) do
      post :change_piece_justificative_template, params: {
        id: procedure.id,
        type_de_champ: { stable_id: other_type_de_champ.stable_id, piece_justificative_template: upload },
      }
    rescue ActiveRecord::RecordNotFound
      nil
    end

    it "does not update the template of a type de champ from a different procedure" do
      expect { cross_procedure_request }
        .not_to change { other_type_de_champ.reload.piece_justificative_template.blob.id }
    end

    it "updates the template of a type de champ of the procedure" do
      type_de_champ = procedure.draft_revision.type_de_champs.first

      post :change_piece_justificative_template, params: {
        id: procedure.id,
        type_de_champ: { stable_id: type_de_champ.stable_id, piece_justificative_template: upload },
      }

      expect(type_de_champ.reload.piece_justificative_template.blob.filename.to_s).to eq("RIB.pdf")
    end
  end

  describe '#delete_administrateur' do
    let(:procedure) { create(:procedure, :with_service, administrateurs: [administrateur, autre_administrateur]) }
    let(:administrateur) { create(:administrateur, email: super_admin.email) }

    subject(:delete_request) { put :delete_administrateur, params: { id: procedure.id } }

    it "removes the current administrateur from the procedure" do
      delete_request
      expect(procedure.administrateurs).to eq([autre_administrateur])
    end

    context 'when the current administrateur has been added as instructeur too' do
      let(:instructeur) { create(:instructeur) }
      let(:administrateur) { create(:administrateur, email: super_admin.email, instructeur: instructeur) }

      before do
        procedure.groupe_instructeurs.map do |groupe_instructeur|
          instructeur.assign_to.create!(groupe_instructeur: groupe_instructeur, manager: true)
        end
      end

      it "removes the instructeur from the procedure" do
        delete_request
        instructeur.groupe_instructeurs.each do |groupe_instructeur|
          expect(groupe_instructeur.instructeurs).not_to include(instructeur)
        end
      end
    end
  end

  describe '#add_administrateur_and_instructeur_edit' do
    render_views

    let(:procedure) { procedures.individual }

    it 'renders the confirmation page with the OTP input' do
      get :add_administrateur_and_instructeur_edit, params: { id: procedure.id }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(procedure.libelle)
      expect(response.body).to include(autre_administrateur.email)
      expect(response.body).to include('name="otp_attempt"')
    end

    context 'when the procedure has no administrateur left' do
      before { procedure.administrateurs_procedures.delete_all }

      it 'does not claim administrateurs it cannot name' do
        get :add_administrateur_and_instructeur_edit, params: { id: procedure.id }

        expect(response.body).not_to include('Administrateurs actuels')
      end
    end
  end

  describe '#add_administrateur_and_instructeur' do
    let(:super_admin) { create(:super_admin, :with_otp) }
    let(:otp_attempt) { current_otp_for(super_admin) }
    let(:procedure) { procedures.individual }

    subject { post :add_administrateur_and_instructeur, params: { id: procedure.id, otp_attempt: } }

    it_behaves_like "a manager action gated by a fresh super-admin OTP" do
      let!(:administrateur) { create(:administrateur, email: super_admin.email) }
      let(:other_procedure) { procedures.close }
      let(:action_matcher) { change { AdministrateursProcedure.where(administrateur:, manager: true).count } }
      let(:replay_subject) do
        -> { post :add_administrateur_and_instructeur, params: { id: other_procedure.id, otp_attempt: } }
      end
    end

    context "when the current super admin is not an administrateur and not an instructeur of the procedure" do
      before { administrateur }
      it "adds the current super admin as administrateur and instructeur to the procedure" do
        subject
        expect(procedure.administrateurs).to include(administrateur)
        expect(procedure.instructeurs).to include(administrateur.instructeur)
        expect(flash[:alert]).to be_nil
        expect(flash[:notice]).to eq("L’administrateur #{administrateur.email} a été ajouté à la démarche. L’instructeur #{administrateur.instructeur.email} a été ajouté à la démarche.")
      end
    end

    context "when the current super admin is an instructor of the procedure but not an administrator" do
      let!(:administrateur) { create(:administrateur, email: super_admin.email, instructeur: instructeur) }
      let(:instructeur) { create(:instructeur) }

      before do
        procedure.groupe_instructeurs.map do |groupe_instructeur|
          groupe_instructeur.add_instructeurs(emails: [instructeur.email])
        end
      end

      it "adds the current super admin as administrateur to the procedure" do
        subject
        expect(procedure.administrateurs).to include(administrateur)
        expect(procedure.instructeurs).to include(administrateur.instructeur)
        expect(flash[:alert]).to be_nil
        expect(flash[:notice]).to eq("L’administrateur #{administrateur.email} a été ajouté à la démarche. L’instructeur #{instructeur.email} a été ajouté à la démarche.")
      end
    end

    context "when the current super admin is an administrator of the procedure but not an instructor" do
      let(:procedure) { create(:procedure, administrateurs: [administrateur, autre_administrateur]) }

      it "adds the current super admin as instructor to the procedure" do
        subject
        expect(procedure.administrateurs).to include(administrateur)
        expect(procedure.instructeurs).to include(administrateur.instructeur)
        expect(flash[:alert]).to be_nil
        expect(flash[:notice]).to eq("L’administrateur #{administrateur.email} a été ajouté à la démarche. L’instructeur #{administrateur.instructeur.email} a été ajouté à la démarche.")
      end
    end
  end
end
