# frozen_string_literal: true

describe Instructeurs::ExportTemplatesController, type: :controller do
  before { sign_in(instructeur.user) }

  let_it_be(:instructeur, reload: true) { create(:instructeur) }
  let_it_be(:procedure) do
    create(
      :procedure, instructeurs: [instructeur],
      public_type_de_champs: [{ type: :piece_justificative, libelle: "pj1", stable_id: 3 }]
    )
  end
  let(:groupe_instructeur) { procedure.defaut_groupe_instructeur }
  let(:groupe_instructeur_id) { groupe_instructeur.id }

  let(:export_template_params) do
    {
      name: "coucou",
      kind: "zip",
      groupe_instructeur_id:,
      export_pdf:,
      dossier_folder: item_params(text: "DOSSIER_"),
      attestation: item_params(text: "attestation"),
      pjs: [pj_item_params(stable_id: 3, text: "avis-commission-"), pj_item_params(stable_id: 666, text: "evil-hack")],
    }
  end

  let(:export_pdf) { item_params(text: "mon_export_") }

  describe '#new' do
    subject { get :new, params: { procedure_id: procedure.id } }

    it do
      subject
      expect(assigns(:export_template)).to be_present
    end

    context 'with repeatable blocks in the form and in the private annotations' do
      render_views

      let(:procedure_with_blocks) do
        create(
          :procedure, instructeurs: [instructeur],
          public_type_de_champs: [{ type: :repetition, children: [{ type: :text }] }],
          private_type_de_champs: [{ type: :repetition, children: [{ type: :text }] }]
        )
      end

      subject { get :new, params: { procedure_id: procedure_with_blocks.id, kind: 'xlsx' } }

      it 'warns about the column count under both sections' do
        subject
        expect(response.body.scan('Si vous sélectionnez des champs issus d’un bloc répétable').size).to eq(2)
        expect(response.body).to include('qu’un usager aura ajoutés')
        expect(response.body).to include('qu’un instructeur aura ajoutés')
      end

      it 'marks the repetition layout as required' do
        subject
        expect(response.parsed_body.css('input[name="export_template[repetition_layout]"][required]').size).to eq(2)
      end

      it 'announces the warning to screen readers when it appears' do
        subject
        expect(response.parsed_body.css('[aria-live="polite"] > [data-export-template-kind-target="csvOnly"]').size).to eq(2)
      end
    end
  end

  describe '#create' do
    let(:create_params) { export_template_params }
    subject { post :create, params: { procedure_id: procedure.id, export_template: create_params } }

    context 'with valid params' do
      it 'works' do
        subject
        expect(response).to redirect_to(export_templates_instructeur_procedure_path(procedure))
        expect(flash.notice).to eq "Le modèle d’export coucou a bien été créé"
        expect(ExportTemplate.last.pjs).not_to be_blank
        expect(ExportTemplate.last.commentaires_attachments).to be_falsey
        expect(ExportTemplate.last.avis_attachments).to be_falsey
        expect(ExportTemplate.last.justificatif_motivation).to be_falsey
      end
    end

    context 'with invalid params' do
      let(:export_pdf) do
        item_params(text: 'toto').merge("template" => { "content" => [{ "content" => "invalid" }] }.to_json)
      end

      it 'display error notification' do
        subject
        expect(flash.alert).to be_present
      end
    end

    context 'with attachments checked' do
      let(:create_params) { export_template_params.merge({ commentaires_attachments: 1, avis_attachments: 1, justificatif_motivation: 1 }) }

      it 'works' do
        subject
        expect(ExportTemplate.last.commentaires_attachments).to be_truthy
        expect(ExportTemplate.last.avis_attachments).to be_truthy
        expect(ExportTemplate.last.justificatif_motivation).to be_truthy
      end
    end

    context 'with a repetition layout' do
      let(:create_params) { export_template_params.merge(kind: 'xlsx', repetition_layout: 'inline') }

      it 'saves the layout' do
        subject
        expect(ExportTemplate.find_by(name: 'coucou')).to be_repetition_layout_inline
      end
    end

    context 'with procedure not accessible by current instructeur' do
      let(:another_procedure) { create(:procedure) }
      subject { post :create, params: { procedure_id: another_procedure.id, export_template: export_template_params } }

      it 'raise exception' do
        expect { subject }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    context 'with invalid groupe_instructeur_id' do
      let(:groupe_instructeur_id) { create(:groupe_instructeur).id }

      it 'display error notification' do
        expect { subject }.not_to change(ExportTemplate, :count)
        expect(flash.alert).to eq("Vous n’avez pas le droit de créer un modèle d’export pour ce groupe")
      end

      context 'when the instructeur uses the english interface' do
        before { instructeur.user.update!(locale: 'en') }

        it 'translates the error notification' do
          subject
          expect(flash.alert).to eq("You are not allowed to create an export template for this team")
        end
      end
    end

    context 'without pjs' do
      let(:create_params) { export_template_params.tap { _1.delete(:pjs) } }

      it 'works' do
        subject

        expect(flash.notice).to eq "Le modèle d’export coucou a bien été créé"
        expect(ExportTemplate.last.pjs).to match_array([])
      end
    end

    context 'with tabular params' do
      let(:procedure) do
        create(
          :procedure, instructeurs: [instructeur],
          public_type_de_champs: [{ type: :text, libelle: 'un texte', stable_id: 1 }]
        )
      end

      let(:exported_columns) do
        [
          { id: procedure.find_column(label: 'Demandeur').id, libelle: 'Demandeur' },
          { id: procedure.find_column(label: 'Date du dernier évènement').id, libelle: 'Date du dernier évènement' },
        ].map(&:to_json)
      end

      let(:create_params) do
        {
          name: "ExportODS",
          kind: "ods",
          groupe_instructeur_id: groupe_instructeur.id,
          export_pdf: item_params(text: "export"),
          dossier_folder: item_params(text: "dossier"),
          attestation: item_params(text: "attestation"),
          exported_columns:,
        }
      end

      context 'with valid params' do
        it 'redirect to some page' do
          subject
          expect(response).to redirect_to(export_templates_instructeur_procedure_path(procedure))
          expect(flash.notice).to eq "Le modèle d’export ExportODS a bien été créé"
          expect(ExportTemplate.last.exported_columns.map(&:libelle)).to match_array ['Demandeur', 'Date du dernier évènement']
        end
      end

      context 'with an invalid repetition layout' do
        render_views

        let(:create_params) { super().merge(repetition_layout: 'foo') }

        it 'renders the form again' do
          subject
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body.css('input[name="export_template[name]"]')).to be_present
        end
      end
    end
  end

  describe '#edit' do
    let(:export_template) { create(:export_template, groupe_instructeur:) }
    subject { get :edit, params: { procedure_id: procedure.id, id: export_template.id } }

    it 'render edit' do
      subject
      expect(response).to render_template(:edit)
    end

    context "with export_template not accessible by current instructeur" do
      let(:another_groupe_instructeur) { create(:groupe_instructeur) }
      let(:export_template) { create(:export_template, groupe_instructeur: another_groupe_instructeur) }

      it 'raise exception' do
        expect { subject }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    context "with export_template belonging to another procedure of the current instructeur" do
      let(:other_procedure) { create(:procedure, instructeurs: [instructeur]) }
      let(:export_template) { create(:export_template, groupe_instructeur: other_procedure.defaut_groupe_instructeur) }

      it 'raise exception' do
        expect { subject }.to raise_error(ActiveRecord::RecordNotFound)
      end
    end
  end

  describe '#update' do
    let(:export_template) { create(:export_template, groupe_instructeur:) }
    let(:export_pdf) { item_params(text: "exPort_") }

    subject { put :update, params: { procedure_id: procedure.id, id: export_template.id, export_template: export_template_params } }

    context 'with valid params' do
      it 'redirect to some page' do
        subject
        expect(response).to redirect_to(export_templates_instructeur_procedure_path(procedure))
        expect(flash.notice).to eq "Le modèle d’export coucou a bien été modifié"

        export_template.reload

        expect(export_template.export_pdf.template_json).to eq(item_params(text: "exPort_")["template"])
        expect(export_template.pjs.map(&:template_json)).to eq([item_params(text: "avis-commission-")["template"]])
      end
    end

    context 'with invalid params' do
      let(:export_pdf) do
        item_params(text: 'a').merge("template" => { "content" => [{ "content" => "invalid" }] }.to_json)
      end

      it 'display error notification' do
        subject
        expect(flash.alert).to be_present
      end
    end

    context 'with invalid groupe_instructeur_id' do
      let(:groupe_instructeur_id) { create(:groupe_instructeur).id }

      it 'display error notification' do
        subject
        expect(export_template.export_pdf.template_json).not_to eq(item_params(text: "exPort_")["template"])
        expect(flash.alert).to be_present
      end
    end

    context "with export_template belonging to another procedure of the current instructeur" do
      let(:other_procedure) { create(:procedure, instructeurs: [instructeur]) }
      let(:export_template) { create(:export_template, groupe_instructeur: other_procedure.defaut_groupe_instructeur) }

      it 'does not move the export template into the URL procedure' do
        expect { subject }.to raise_error(ActiveRecord::RecordNotFound)
        expect(export_template.reload.groupe_instructeur).to eq(other_procedure.defaut_groupe_instructeur)
      end
    end

    context 'for tabular' do
      let(:exported_columns) do
        [
          { id: procedure.find_column(label: 'Demandeur').id, libelle: 'Demandeur' },
          { id: procedure.find_column(label: 'Date du dernier évènement').id, libelle: 'Date du dernier évènement' },
        ].map(&:to_json)
      end

      let(:export_template_params) do
        {
          name: "ExportODS",
          kind: "ods",
          groupe_instructeur_id: groupe_instructeur.id,
          export_pdf: item_params(text: "export"),
          dossier_folder: item_params(text: "dossier"),
          attestation: item_params(text: "attestation"),
          exported_columns:,
        }
      end

      context 'with valid params' do
        it 'redirect to some page' do
          subject
          expect(response).to redirect_to(export_templates_instructeur_procedure_path(procedure))
          expect(flash.notice).to eq "Le modèle d’export ExportODS a bien été modifié"
          expect(ExportTemplate.last.exported_columns.map(&:libelle)).to match_array ['Demandeur', 'Date du dernier évènement']
        end
      end

      context 'with an invalid repetition layout' do
        render_views

        let(:export_template_params) { super().merge(repetition_layout: 'foo') }

        it 'renders the form again' do
          subject
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body.css('input[name="export_template[name]"]')).to be_present
        end
      end
    end
  end

  describe '#destroy' do
    let(:export_template) { create(:export_template, groupe_instructeur:) }
    subject { delete :destroy, params: { procedure_id: procedure.id, id: export_template.id } }

    context 'with valid params' do
      it 'redirect to some page' do
        subject
        expect(response).to redirect_to(export_templates_instructeur_procedure_path(procedure))
        expect(flash.notice).to eq "Le modèle d’export Mon export a bien été supprimé"
      end
    end

    context "with export_template belonging to another procedure of the current instructeur" do
      let(:other_procedure) { create(:procedure, instructeurs: [instructeur]) }
      let(:export_template) { create(:export_template, groupe_instructeur: other_procedure.defaut_groupe_instructeur) }

      it 'does not destroy the export template of the other procedure' do
        export_template
        expect { subject }.to raise_error(ActiveRecord::RecordNotFound)
        expect(ExportTemplate.exists?(export_template.id)).to be(true)
      end
    end
  end

  describe '#preview' do
    render_views

    let(:export_template) { create(:export_template, groupe_instructeur:) }
    let!(:dossier) { create(:dossier, :en_construction, procedure:) }
    let(:dossier_id) { nil }

    subject { put :preview, params: { procedure_id: procedure.id, id: export_template.id, dossier_id:, export_template: export_template_params }, format: :turbo_stream }

    it 'previews a dossier of the instructeur' do
      subject
      expect(response.body).to include "DOSSIER_#{dossier.id}"
      expect(response.body).to include "mon_export_#{dossier.id}.pdf"
    end

    context 'with a chosen dossier' do
      let(:chosen) { create(:dossier, :accepte, procedure:) }
      let(:dossier_id) { chosen.id }

      it { subject; expect(response.body).to include "DOSSIER_#{chosen.id}" }

      it 'counts the dossiers offered for the preview among those the session has seen' do
        subject

        expect(instructeur.user.user_sessions.sole.seen_dossiers_count).to eq(2)
      end
    end

    context 'with a dossier of a groupe the instructeur does not belong to' do
      let(:dossier_id) { create(:dossier, :accepte, procedure:, groupe_instructeur: create(:groupe_instructeur, procedure:)).id }

      it { subject; expect(response.body).not_to include "DOSSIER_#{dossier_id}" }
    end
  end

  def pj_item_params(stable_id:, text:, enabled: true)
    item_params(text: text, enabled: enabled).merge("stable_id" => stable_id.to_s)
  end

  def item_params(text:, enabled: true)
    {
      "enabled" => enabled,
      "template" => {
        "type" => "doc",
        "content" => content(text:),
      }.to_json,
    }
  end

  def content(text:)
    [
      {
        "type" => "paragraph",
        "content" => [
          { "text" => text, "type" => "text" },
          { "type" => "mention", "attrs" => { "id" => "dossier_number", "label" => "numéro du dossier" } },
        ],
      },
    ]
  end
end
