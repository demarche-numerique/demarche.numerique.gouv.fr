# frozen_string_literal: true

RSpec.describe Dossiers::BatchOperationComponent, type: :component do
  include ActionView::Context
  include ActionView::Helpers::FormHelper
  include ActionView::Helpers::FormOptionsHelper

  describe "available_operations" do
    # a disabled menuitem stays focusable: aria-disabled, not disabled
    def have_disabled_menuitem(label)
      have_selector('button[role="menuitem"][aria-disabled="true"]', exact_text: label, normalize_ws: true)
    end

    let(:component) do
      cmp = nil
      form_for(BatchOperation.new, url: Rails.application.routes.url_helpers.instructeur_batch_operations_path(procedure_id: 1), method: :post, data: { controller: 'batch-operation' }) do |_form|
        cmp = described_class.new(statut: statut, procedure: procedure)
      end
      cmp
    end

    let(:user) { instructeurs.default.user }
    let(:procedure) { create(:procedure) }

    before do
      allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(user)
    end

    subject { render_inline(component).to_html }

    context 'statut traite' do
      let(:statut) { 'traites' }
      it do
        is_expected.to have_button('Déplacer les dossiers dans « à archiver »', disabled: true)
        is_expected.to have_button('Mettre les dossiers à la corbeille', disabled: true)
        is_expected.to have_button('Envoyer un message aux usagers', disabled: true)
      end
    end

    context 'statut traites while the archive warning is shown' do
      let(:statut) { 'traites' }

      it do
        is_expected.to have_selector("button[value='archiver'][aria-controls='modal-archive-batch'][data-modal-type='archive']")
        is_expected.to have_selector('dialog#modal-archive-batch', visible: :all)
      end
    end

    context 'statut traites once the archive warning is dismissed' do
      let(:statut) { 'traites' }

      before { InstructeursProcedure.find_or_initialize_by(instructeur: user.instructeur, procedure:).update!(position: 1, archive_warning_dismissed: true) }

      it do
        is_expected.to have_selector("button[value='archiver']:not([aria-controls])")
        is_expected.not_to have_selector('dialog#modal-archive-batch', visible: :all)
      end
    end

    context 'statut tous while the archive warning is shown' do
      let(:statut) { 'tous' }

      it { is_expected.to have_selector("button[value='archiver'][aria-controls='modal-archive-batch']") }
    end

    context 'statut suivis' do
      let(:statut) { 'suivis' }

      it do
        is_expected.to have_button('Passer les dossiers en instruction', disabled: true)
        is_expected.to have_button('Rendre une décision', disabled: true)
        is_expected.to have_button('Autres actions multiples', disabled: true)
        is_expected.to have_disabled_menuitem('Repasser les dossiers en construction')
        is_expected.to have_disabled_menuitem('Ne plus suivre les dossiers')
        is_expected.to have_disabled_menuitem('Demander un avis externe')
        is_expected.to have_disabled_menuitem('Envoyer un message aux usagers')
      end

      it 'renders the other operations as a menu' do
        is_expected.to have_selector('button[aria-haspopup="menu"]', text: 'Autres actions multiples')
        is_expected.to have_selector('#state-menu[role="menu"] li[role="none"] > button[role="menuitem"]', text: 'Ne plus suivre les dossiers')
      end

      it 'renders the instruction modal outside the batch form' do
        is_expected.to have_selector('#modal-instruction-button')
        is_expected.to have_selector('#modal-instruction-title', text: 'Rendre une décision sur les dossiers')
        is_expected.to have_text('Accepter les dossiers')
        is_expected.not_to have_selector('form #modal-instruction-button')
      end

      context 'modals' do
        let(:modal_html) { subject }

        it_behaves_like 'a labelled DSFR modal', 'modal-avis-batch'
        it_behaves_like 'a labelled DSFR modal', 'modal-commentaire-batch'
      end

      context 'with expert review disallowed procedure' do
        before {
          procedure.update!(allow_expert_review: false)
        }
        it do
          is_expected.to have_button('Passer les dossiers en instruction', disabled: true)
          is_expected.to have_button('Rendre une décision', disabled: true)
          is_expected.to have_button('Autres actions multiples', disabled: true)
          is_expected.to have_disabled_menuitem('Repasser les dossiers en construction')
          is_expected.to have_disabled_menuitem('Ne plus suivre les dossiers')
          is_expected.not_to have_button('Demander un avis externe')
        end
      end
    end

    context 'statut a-suivre' do
      let(:statut) { 'a-suivre' }
      it do
        is_expected.to have_button('Passer les dossiers en instruction', disabled: true)
        is_expected.to have_button('Suivre les dossiers', disabled: true)
        is_expected.to have_button('Envoyer un message aux usagers', disabled: true)
      end
    end

    context 'statut tous' do
      let(:statut) { 'tous' }
      it do
        is_expected.to have_button('Envoyer un message aux usagers', disabled: true)
        is_expected.to have_button('Rendre une décision', disabled: true)
        is_expected.to have_button('Autres actions multiples', disabled: true)
        is_expected.to have_disabled_menuitem('Suivre les dossiers')
        is_expected.to have_disabled_menuitem('Ne plus suivre les dossiers')
        is_expected.to have_disabled_menuitem('Passer les dossiers en instruction')
        is_expected.to have_disabled_menuitem('Repasser les dossiers en construction')
        is_expected.to have_disabled_menuitem('Déplacer les dossiers dans « à archiver »')
        is_expected.to have_disabled_menuitem('Mettre les dossiers à la corbeille')
        is_expected.to have_disabled_menuitem('Demander un avis externe')
      end
    end

    context 'statut supprimes' do
      let(:statut) { 'supprimes' }
      it do
        is_expected.to have_button('Restaurer', disabled: true)
        is_expected.to have_button('Restaurer et conserver un mois de plus', disabled: true)
      end
    end

    context 'labels menu' do
      let(:statut) { 'a-suivre' }
      let(:button_labels) { page.all('button', visible: :all).map { it.text.strip } }

      before do
        create(:label, procedure:)
        render_inline(component)
      end

      %w[a-suivre suivis traites tous expirant archives].each do |tab|
        context "statut #{tab}" do
          let(:statut) { tab }

          it do
            expect(page).to have_button('Ajouter un label', disabled: true)
            expect(page).to have_css("button[data-operation='update_labels'].fr-btn--sm.fr-btn--secondary", text: 'Ajouter un label')
            expect(page).to have_css("form#batch-labels-load-form[action$='batch_labels_menu']", visible: :all)
            expect(page).to have_css("form#batch-labels-form[action$='create_batch_labels']", visible: :all)
            expect(page).to have_no_css("form[data-turbo-confirm]#batch-labels-form", visible: :all)
            expect(page).to have_no_css("form form", visible: :all)
            expect(page).to have_css("#batch-labels-menu.dropdown-label:not(.left-aligned) #batch-labels-menu-content", visible: :all)
          end
        end
      end

      context 'statut a-suivre inline buttons' do
        it do
          expect(page).to have_no_css("form#new_batch_operation #batch-labels-menu", visible: :all)
          expect(page).to have_css("form#new_batch_operation + .dropdown #batch-labels-menu_button", visible: :all)
        end
      end

      %w[suivis tous].each do |tab|
        context "statut #{tab} with the other actions menu" do
          let(:statut) { tab }

          it do
            expect(button_labels.index('Ajouter un label')).to eq(button_labels.index('Autres actions multiples') - 1)
          end
        end
      end

      context 'statut supprimes' do
        let(:statut) { 'supprimes' }

        it { expect(page).to have_no_button('Ajouter un label', disabled: :all) }
      end
    end

    context 'labels menu on a procedure without label' do
      let(:statut) { 'a-suivre' }

      before { render_inline(component) }

      it do
        expect(page).to have_no_button('Ajouter un label', disabled: :all)
        expect(page).to have_no_css("#batch-labels-form", visible: :all)
      end
    end
  end

  describe "operations_for_dossier" do
    let(:procedure) { create(:procedure) }
    let(:statut) { 'whatever' }
    let(:instructeur) { create(:instructeur) }

    subject { described_class.new(statut:, procedure:, followed_dossier_ids: instructeur.followed_dossiers.ids).operations_for_dossier(dossier) }

    context "when rendered for each row of the dossier list" do
      let(:dossier) { create(:dossier, :en_instruction) }

      it "does not query the database" do
        component = described_class.new(statut:, procedure:, followed_dossier_ids: [dossier.id])

        queries = []
        ActiveSupport::Notifications.subscribed(-> (*, payload) { queries << payload[:sql] }, 'sql.active_record') do
          expect(component.operations_for_dossier(dossier)).to include("unfollow")
        end

        expect(queries).to eq([])
      end
    end

    context "when the dossier is en_construction" do
      let(:dossier) { create(:dossier, :en_construction) }

      it do
        expect(subject).to match_array(["passer_en_instruction", "repousser_expiration", "create_avis", "restaurer_repousser_expiration", "follow", "create_commentaire", "update_labels"])
      end
    end

    context "when the dossier is en_instruction" do
      let(:dossier) { create(:dossier, :en_instruction) }

      it do
        expect(subject).to match_array([
          "repasser_en_construction",
          "create_avis",
          "instruction",
          "follow",
          "create_commentaire",
          "update_labels",
        ])
      end
    end

    context "when the dossier is termine" do
      context "and visible by administration" do
        let(:dossier) { create(:dossier, :accepte) }

        it do
          expect(subject).to match_array(["archiver", "desarchiver", "supprimer", "repousser_expiration", "restaurer", "follow", "create_commentaire", "update_labels"])
        end
      end

      context "and hidden by administration" do
        let(:dossier) { create(:dossier, :accepte, hidden_by_administration_at: Time.zone.now) }

        it do
          expect(subject).to match_array(["archiver", "desarchiver", "supprimer", "repousser_expiration", "restaurer", "follow", "create_commentaire", "update_labels"])
        end
      end

      context "and hidden by expired" do
        let(:dossier) { create(:dossier, :accepte, hidden_by_expired_at: Time.zone.now) }

        it do
          expect(subject).to match_array(["archiver", "desarchiver", "supprimer", "repousser_expiration", "restaurer_repousser_expiration", "follow", "create_commentaire", "update_labels"])
        end
      end

      context "and followed by instructeur" do
        let(:dossier) { create(:dossier, :accepte) }

        before { instructeur.follow(dossier) }

        it do
          expect(subject).to match_array(["archiver", "desarchiver", "repousser_expiration", "restaurer", "supprimer", "unfollow", "create_commentaire", "update_labels"])
        end
      end
    end
  end
end
