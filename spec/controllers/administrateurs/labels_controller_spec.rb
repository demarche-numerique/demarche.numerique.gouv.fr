# frozen_string_literal: true

describe Administrateurs::LabelsController, type: :controller do
  let(:admin) { administrateurs.default }
  let(:procedure) { procedures.individual }
  # Administers no procedure, so not `procedure` either
  let(:other_admin) { administrateurs.blank }

  describe '#index' do
    render_views
    let!(:label_1) { create(:label, procedure:) }
    let!(:label_2) { create(:label, procedure:) }
    let!(:label_3) { create(:label, procedure:) }

    before do
      sign_in(admin.user)
    end

    subject { get :index, params: { procedure_id: procedure.id } }

    it 'displays all procedure labels' do
      subject
      expect(response.body).to have_link("Nouveau label")
      expect(response.body).to have_link("Modifier", count: 3)
      expect(response.body).to have_button("Supprimer", count: 3)
      expect(response.body).to have_link("Personnaliser l’ordre")
      expect(response.body).to have_css("h1", text: "Labels")
      expect(response.body).to have_css("table[aria-labelledby='labels-list-title']")
      expect(response.body).to have_css("h2#labels-list-title", text: "Liste des labels")
    end
  end

  describe '#new' do
    render_views
    let!(:label) { create(:label, procedure:, name: 'Label existant') }

    before { sign_in(admin.user) }

    it 'renders the form with a reminder of existing labels' do
      get :new, params: { procedure_id: procedure.id }
      expect(response.body).to have_css("h1", text: "Créer un nouveau label")
      expect(response.body).to have_link("Liste de tous les labels")
      expect(response.body).to have_text("Rappel des labels existants")
      expect(response.body).to have_text("Label existant")
      expect(response.body).to have_field("label[color]", type: :radio)
      expect(response.body).to have_text("Le nom ne doit pas dépasser 30 caractères.")
    end

    it 'renders the name hint in English' do
      admin.user.update!(locale: 'en')
      get :new, params: { procedure_id: procedure.id }
      expect(response.body).to have_text("The name must not exceed 30 characters.")
    end

    it 'takes the name hint limit from the model' do
      stub_const('Label::NAME_MAX_LENGTH', 42)
      get :new, params: { procedure_id: procedure.id }
      expect(response.body).to have_text("Le nom ne doit pas dépasser 42 caractères.")
      expect(response.body).to have_css("input[name='label[name]'][maxlength='42']")
    end
  end

  describe '#edit' do
    render_views
    let!(:label) { create(:label, procedure:) }

    before { sign_in(admin.user) }

    it 'renders the form' do
      get :edit, params: { procedure_id: procedure.id, id: label.id }
      expect(response.body).to have_css("h1", text: "Modifier le label")
      expect(response.body).to have_link("Liste de tous les labels")
      expect(response.body).to have_field("label[name]", with: label.name)
    end
  end

  describe '#create' do
    before do
      sign_in(admin.user)
    end

    subject { post :create, params: params }

    context 'when submitting a new label' do
      let(:params) do
        {
          label: {
            name: 'Nouveau label',
                    color: 'green-bourgeon',
          },
        procedure_id: procedure.id,
        }
      end

      it { expect { subject }.to change { procedure.labels.count }.by(1) }

      it 'creates a new label' do
        subject
        expect(flash.alert).to be_nil
        expect(flash.notice).to eq('Le label a bien été créé')
        label = procedure.labels.last
        expect(label.name).to eq('Nouveau label')
        expect(label.color).to eq('green_bourgeon')
      end
    end

    context 'when submitting an invalid label' do
      let(:params) { { label: { name: 'Nouveau label' }, procedure_id: procedure.id } }
      let!(:existing_label) { create(:label, procedure:) }

      it { expect { subject }.not_to change { procedure.labels.count } }

      it 'does not create a new label' do
        subject
        expect(flash.alert).to eq(["Le champ « Couleur » doit être rempli"])
        expect(response).to render_template(:new)
        expect(assigns(:label).name).to eq('Nouveau label')
        expect(assigns(:labels)).to eq([existing_label])
      end
    end

    context 'when submitting a label for a not own procedure' do
      before { sign_in(other_admin.user) }

      let(:params) do
        {
          label: {
            name: 'Nouveau label',
            color: 'green-bourgeon',
          },
        procedure_id: procedure.id,
        }
      end

      it { expect { subject }.not_to change { procedure.labels.count } }

      it 'does not create a new label' do
        subject
        expect(flash.alert).to eq("Démarche inexistante")
        expect(response.status).to eq(404)
      end
    end
  end

  describe '#update' do
    let!(:label) { create(:label, procedure:) }
    let(:label_params) { { name: 'Nouveau nom' } }
    let(:params) { { id: label.id, label: label_params, procedure_id: procedure.id } }

    before do
      sign_in(admin.user)
    end

    subject { patch :update, params: }

    context 'when updating a label' do
      it 'updates correctly' do
        travel(1.second)
        subject
        expect(flash.alert).to be_nil
        expect(flash.notice).to eq('Le label a bien été modifié')
        expect(label.reload.name).to eq('Nouveau nom')
        expect(label.reload.color).to eq('green_bourgeon')
        expect(label.reload.updated_at).not_to eq(label.reload.created_at)
        expect(response).to redirect_to(admin_procedure_labels_path(procedure_id: procedure.id))
      end
    end

    context 'when updating a service with invalid data' do
      let(:label_params) { { name: '' } }

      it 'does not update' do
        subject
        expect(flash.alert).not_to be_nil
        expect(response).to render_template(:edit)
        expect(assigns(:labels)).to eq([label])
        expect(label.reload.updated_at).to eq(label.reload.created_at)
      end
    end

    context 'when updating a label for a not own procedure' do
      before { sign_in(other_admin.user) }

      it 'does not update' do
        subject
        expect(label.reload.updated_at).to eq(label.reload.created_at)
      end
    end
  end

  describe '#order_positions' do
    render_views

    before { sign_in(admin.user) }

    it 'renders the page title as the only h1' do
      get :order_positions, params: { procedure_id: procedure.id }
      expect(response.body).to have_css("h1", count: 1)
      expect(response.body).to have_css("h1.fr-h3", text: "Personnaliser l’ordre des 0 labels")
    end
  end

  describe '#update_order_positions' do
    before do
      sign_in(admin.user)
    end

    subject { patch :update_order_positions, params: }

    context 'when reordering labels of own procedure' do
      let!(:label_a) { create(:label, procedure:, position: 0) }
      let!(:label_b) { create(:label, procedure:, position: 1) }
      let(:params) { { procedure_id: procedure.id, ordered_label_ids: [label_b.id, label_a.id] } }

      it 'updates positions of procedure labels' do
        subject
        expect(label_a.reload.position).to eq(1)
        expect(label_b.reload.position).to eq(0)
      end

      it 'flashes the notice in the admin locale' do
        admin.user.update!(locale: 'en')
        subject
        expect(flash.notice).to eq('The order of labels has been updated.')
      end
    end

    context 'when ordered_label_ids reference labels of another procedure' do
      let(:other_procedure) { procedures.brouillon }
      let!(:other_label_first)  { create(:label, procedure: other_procedure, position: 0) }
      let!(:other_label_second) { create(:label, procedure: other_procedure, position: 1) }
      let!(:other_label_third)  { create(:label, procedure: other_procedure, position: 2) }

      let(:params) do
        {
          procedure_id: procedure.id,
          ordered_label_ids: [other_label_third.id, other_label_second.id, other_label_first.id],
        }
      end

      it 'does not change positions of labels belonging to another procedure' do
        expect { subject }.not_to change { other_procedure.labels.reorder(:id).pluck(:position) }
      end
    end
  end

  describe '#destroy' do
    let(:label) { create(:label, procedure:) }

    before do
      sign_in(admin.user)
    end

    subject { delete :destroy, params: }

    context "when deleting a label" do
      let(:params) { { id: label.id, procedure_id: procedure.id } }

      it "delete the label" do
        subject
        expect { label.reload }.to raise_error(ActiveRecord::RecordNotFound)
        expect(flash.notice).to eq('Le label a bien été supprimé')
        expect(response).to redirect_to(admin_procedure_labels_path(procedure_id: procedure.id))
      end
    end

    context 'when deleting a label for a not own procedure' do
      before { sign_in(other_admin.user) }

      let(:params) { { id: label.id, procedure_id: procedure.id } }

      it 'does not delete' do
        subject
        expect(flash.alert).to eq("Démarche inexistante")
        expect(response.status).to eq(404)
        expect { label.reload }.not_to raise_error
      end
    end
  end
end
