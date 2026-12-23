# frozen_string_literal: true

describe Instructeurs::BatchOperationsController, type: :controller do
  let(:instructeur) { instructeurs.default }
  let(:procedure) { procedures.individual }
  let(:dossier) { create(:dossier, :accepte, :with_individual, procedure: procedure) }

  describe '#POST create' do
    before { sign_in(instructeur.user) }

    def archive_warning_dismissed_on(procedure)
      InstructeursProcedure.find_by(instructeur:, procedure:)&.archive_warning_dismissed || false
    end

    let(:params) do
      {
        procedure_id: procedure.id,
        batch_operation: {
          operation: BatchOperation.operations.fetch(:archiver),
          dossier_ids: [dossier.id],
        },
        statut: 'a-suivre',
      }
    end

    subject { post :create, params: params }

    context 'ACL' do
      let(:params) do
        {
          procedure_id: create(:procedure).id,
          statut: 'a-suivre',
        }
      end

      it 'fails when procedure does not belongs to instructeur' do
        expect(subject).to have_http_status(302)
        expect(flash.alert).to eq("Vous n’avez pas accès à cette démarche")
      end

      context 'when the instructeur uses the english interface' do
        before { instructeur.user.update!(locale: 'en') }

        it 'translates the alert' do
          subject
          expect(flash.alert).to eq("You do not have access to this procedure")
        end
      end
    end

    context 'success with valid dossier_ids' do
      it 'creates a batch operation for our signed in instructeur' do
        expect { subject }.to change { instructeur.batch_operations.count }.by(1)
      end
      it 'created a batch operation contains dossiers, instructeur, groupe_instructeur' do
        subject
        batch_operation = BatchOperation.first
        expect(batch_operation.dossiers).to include(dossier)
        expect(batch_operation.instructeur).to eq(instructeur)
        expect(batch_operation.groupe_instructeurs.to_a).to eq(instructeur.groupe_instructeurs.where(procedure:).to_a)
      end
      it 'enqueues a BatchOperationJob' do
        expect { subject }.to have_enqueued_job(BatchOperationEnqueueAllJob).with(BatchOperation.last)
      end
    end

    context 'when archiving with dismiss_archive_warning' do
      let(:params) { super().merge(dismiss_archive_warning: '1') }

      it 'remembers that the instructeur dismissed the archive warning' do
        expect { subject }.to change { archive_warning_dismissed_on(procedure) }.from(false).to(true)
      end
    end

    context 'when archiving without dismiss_archive_warning' do
      it 'keeps showing the archive warning' do
        expect { subject }.not_to change { archive_warning_dismissed_on(procedure) }
      end
    end

    context 'when archiving with dismiss_archive_warning but no batch is created' do
      let(:dossier) { create(:dossier, :accepte, :with_individual, batch_operation: create(:batch_operation, :archiver, instructeur:), procedure:) }
      let(:params) { super().merge(dismiss_archive_warning: '1') }

      it 'keeps showing the archive warning' do
        expect { subject }.not_to change { archive_warning_dismissed_on(procedure) }
        expect(flash.alert).to eq("Le traitement de masse n’a pas été lancé. Vérifiez que l’action demandée est possible pour les dossiers sélectionnés")
      end
    end

    context 'when another operation is sent with dismiss_archive_warning' do
      let(:params) do
        super().deep_merge(batch_operation: { operation: BatchOperation.operations.fetch(:supprimer) }, dismiss_archive_warning: '1')
      end

      it 'does not touch the archive warning preference' do
        expect { subject }.not_to change { archive_warning_dismissed_on(procedure) }
      end
    end

    %w[update_labels create_avis create_commentaire unknown].each do |operation|
      context "when the operation is #{operation}" do
        let(:dossier) { create(:dossier, :en_instruction, :with_individual, procedure:) }
        let(:params) { super().deep_merge(batch_operation: { operation: }) }

        it 'creates no batch and sets the failure alert' do
          expect { subject }.not_to change { BatchOperation.where(instructeur:).count }
          expect(flash.alert).to eq("Le traitement de masse n’a pas été lancé. Vérifiez que l’action demandée est possible pour les dossiers sélectionnés")
        end
      end
    end

    context 'with an empty justificatif' do
      let(:dossier) { create(:dossier, :en_instruction, :with_individual, procedure: procedure) }
      let(:params) do
        {
          procedure_id: procedure.id,
          batch_operation: {
            operation: BatchOperation.operations.fetch(:accepter),
            dossier_ids: [dossier.id],
            justificatif_motivation: ActiveStorage::Blob.create_and_upload!(io: StringIO.new(''), filename: 'vide.pdf', content_type: 'application/pdf').signed_id,
          },
          statut: 'a-suivre',
        }
      end

      it 'does not create a batch operation and warns the instructeur' do
        expect { subject }.not_to change { instructeur.batch_operations.count }
        expect(flash.alert.first).to include('est vide (vide.pdf)')
      end
    end

    context 'fails with no dossiers' do
      let(:dossier) { create(:dossier, :en_instruction, procedure: procedure) }

      it 'does not create a batch operation if no dossiers' do
        expect { subject }.not_to change { instructeur.batch_operations.count }
        expect(flash.alert).to eq("Le traitement de masse n’a pas été lancé. Vérifiez que l’action demandée est possible pour les dossiers sélectionnés")
      end
    end

    context 'when no dossier is selected' do
      let(:params) do
        {
          procedure_id: procedure.id,
          batch_operation: { operation: BatchOperation.operations.fetch(:archiver) },
          statut: 'a-suivre',
        }
      end

      it 'does not create a batch operation and warns the instructeur' do
        expect { subject }.not_to change { instructeur.batch_operations.count }
        expect(flash.alert).to eq("Le traitement de masse n’a pas été lancé. Vérifiez que l’action demandée est possible pour les dossiers sélectionnés")
      end
    end

    context 'when dossier_ids are sent as comma-joined strings' do
      let(:other_dossier) { create(:dossier, :accepte, :with_individual, procedure: procedure) }
      let(:params) do
        {
          procedure_id: procedure.id,
          batch_operation: {
            operation: BatchOperation.operations.fetch(:archiver),
            dossier_ids: ["#{dossier.id},#{other_dossier.id}", dossier.id.to_s],
          },
          statut: 'a-suivre',
        }
      end

      it 'splits and deduplicates them' do
        expect { subject }.to change { instructeur.batch_operations.count }.by(1)
        expect(BatchOperation.first.dossiers).to contain_exactly(dossier, other_dossier)
      end
    end
  end

  describe '#POST create_batch_avis' do
    render_views

    before { sign_in(instructeur.user) }

    it 'refuses an account emptied by its migration to ProConnect' do
      mailbox = administrateurs.default.user
      ProConnectMigration.create!(user: mailbox, source_email: mailbox.email, state: :granted, shared: true, pro_connect_email: 'camille.dupont@exemple.fr')
      params = { procedure_id: procedure.id, batch_operation: { dossier_ids: [dossiers.en_instruction.id] }, avis: { emails: [mailbox.email] } }

      expect { post :create_batch_avis, params:, format: :turbo_stream }.not_to change(BatchOperation, :count)
      expect(response.body).to include("Le compte #{mailbox.email} a migré vers ProConnect")
    end
  end

  describe '#POST create_batch_commentaire' do
    before { sign_in(instructeur.user) }

    let(:params) do
      {
        procedure_id: procedure.id,
        batch_operation: {
          operation: BatchOperation.operations.fetch(:create_commentaire),
          dossier_ids: [dossier.id],
        },
        commentaire: {
          body: 'test',
          piece_jointe: nil,
        },
      }
    end

    subject { post :create_batch_commentaire, params: params }

    context 'success with valid dossier_ids' do
      it 'creates a batch operation for our signed in instructeur' do
        expect { subject }.to change { instructeur.batch_operations.count }.by(1)
      end

      it 'created a batch operation that contains dossiers, instructeur, groupe_instructeur' do
        subject
        batch_operation = BatchOperation.first
        expect(batch_operation.dossiers).to include(dossier)
        expect(batch_operation.instructeur).to eq(instructeur)
        expect(batch_operation.groupe_instructeurs.to_a).to eq(instructeur.groupe_instructeurs.where(procedure:).to_a)
      end

      it 'enqueues a BatchOperationJob' do
        expect { subject }.to have_enqueued_job(BatchOperationEnqueueAllJob).with(BatchOperation.last)
      end
    end

    context 'with mark_as_pending_response' do
      let(:params) do
        {
          procedure_id: procedure.id,
          batch_operation: {
            operation: BatchOperation.operations.fetch(:create_commentaire),
            dossier_ids: [dossier.id],
          },
          commentaire: {
            body: 'test',
            piece_jointe: nil,
          },
          mark_as_pending_response: 'true',
        }
      end

      it 'stores the mark_as_pending_response flag in the batch operation' do
        subject
        batch_operation = BatchOperation.first
        expect(batch_operation.mark_as_pending_response).to eq(true)
      end
    end
  end

  describe 'batch labels' do
    render_views

    let(:d1) { dossiers.en_construction }
    let(:d2) { dossiers.en_instruction }
    let!(:urgent) { create(:label, procedure:, name: 'Urgent') }
    let!(:relancer) { create(:label, procedure:, name: 'Relancer') }
    let!(:signer) { create(:label, procedure:, name: 'Signer') }
    let(:foreign_label) { create(:label, procedure: create(:procedure), name: 'Autre') }

    before do
      sign_in(instructeur.user)
      d1.add_label(urgent)
      d1.add_label(relancer)
      d2.add_label(urgent)
    end

    describe '#POST batch_labels_menu' do
      it 'renders the label states of the selection' do
        post :batch_labels_menu, params: { procedure_id: procedure.id, batch_operation: { dossier_ids: ["#{d1.id},#{d2.id}"] } }, format: :turbo_stream
        expect(response.body).to include('batch-labels-menu-content')
        expect(response.body).to include("Ajouter un label sur les 2 dossiers sélectionnés")
      end

      it 'refuses more than 500 dossiers' do
        post :batch_labels_menu, params: { procedure_id: procedure.id, batch_operation: { dossier_ids: (1..501).to_a } }, format: :turbo_stream
        expect(response.body).to include('batch-labels-menu-content')
        expect(response.body).to include("limité à 500 dossiers")
        expect(response.body).not_to include('batch_operation[labels]')
      end

      it 'rejects a procedure of another instructeur' do
        post :batch_labels_menu, params: { procedure_id: create(:procedure).id, batch_operation: { dossier_ids: [d1.id] } }, format: :turbo_stream
        expect(response).to redirect_to(root_path)
        expect(flash.alert).to eq("Vous n’avez pas accès à cette démarche")
      end
    end

    describe '#POST create_batch_labels' do
      let(:dossier_ids) { [d1.id, d2.id] }
      let(:labels) { { signer.id => '1', urgent.id => '0', relancer.id => '0' } }
      let(:params) { { procedure_id: procedure.id, batch_operation: { dossier_ids:, labels: } } }

      subject { post :create_batch_labels, params: }

      def update_labels_batches
        BatchOperation.where(instructeur:, operation: :update_labels)
      end

      it 'creates the batch with what to add and what to remove' do
        expect { subject }.to change { update_labels_batches.count }.by(1)
        batch = update_labels_batches.last
        expect(batch.label_ids_to_add).to eq([signer.id])
        expect(batch.label_ids_to_remove).to contain_exactly(urgent.id, relancer.id)
        expect(batch.dossiers).to contain_exactly(d1, d2)
      end

      context 'when nothing changes' do
        let(:labels) { nil }

        it 'creates nothing and says nothing' do
          expect { subject }.not_to change { update_labels_batches.count }
          expect(flash.alert).to be_nil
          expect(flash.notice).to be_nil
        end
      end

      context 'when the dossiers are held by another batch' do
        before { [d1, d2].each { it.update!(batch_operation: create(:batch_operation, operation: :follow, instructeur:)) } }

        it 'creates nothing and says so' do
          expect { subject }.not_to change { update_labels_batches.count }
          expect(flash.alert).to eq("Les labels n’ont pas été modifiés. Vérifiez que l’action demandée est possible pour les dossiers sélectionnés")
        end
      end

      context 'with a label of another procedure' do
        let(:labels) { { urgent.id => '1', foreign_label.id => '1' } }

        it 'ignores it' do
          expect { subject }.not_to change { update_labels_batches.count }
        end
      end

      context 'with more than 500 dossiers' do
        let(:dossier_ids) { (1..501).to_a }

        it 'refuses and creates nothing' do
          expect { subject }.not_to change { update_labels_batches.count }
          expect(flash.alert).to eq("L’ajout de labels en masse est limité à 500 dossiers. Veuillez restreindre le nombre de dossiers sélectionnés")
        end
      end

      it 'creates a single batch when submitted twice in a row' do
        expect { 2.times { post :create_batch_labels, params: } }
          .to change { update_labels_batches.count }.by(1)
        expect(response).to be_redirect
      end

      context 'when the procedure does not belong to the instructeur' do
        let(:params) { { procedure_id: create(:procedure).id, batch_operation: { dossier_ids: } } }

        it 'redirects with an alert' do
          expect { subject }.not_to change { update_labels_batches.count }
          expect(response).to redirect_to(root_path)
          expect(flash.alert).to eq("Vous n’avez pas accès à cette démarche")
        end
      end
    end
  end
end
