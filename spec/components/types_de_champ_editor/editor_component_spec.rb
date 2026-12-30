# frozen_string_literal: true

describe TypesDeChampEditor::EditorComponent, type: :component do
  let(:revision) { procedure.draft_revision }
  let(:procedure) { create(:procedure, private_type_de_champs:, public_type_de_champs:) }
  let(:private_type_de_champs) { [{ type: :repetition, children: [], libelle: 'private' }] }
  let(:public_type_de_champs) { [{ type: :repetition, children: [], libelle: 'public' }] }

  describe 'render' do
    subject { render_inline(described_class.new(revision:, is_annotation:)) }

    context 'public_type_de_champs' do
      let(:is_annotation) { false }

      it 'does not render private champs errors' do
        expect(subject).not_to have_text("private")
        expect(subject).to have_selector("a", text: "public")
        expect(subject).to have_text("doit comporter au moins un champ répétable")
      end

      it 'renders the template the lists of targets get filled in from' do
        expect(subject).to have_selector('#condition-targets-template', visible: :all)
      end

      context 'when public champs may cite private annotations, their lists of targets listing them in full' do
        before { Flipper.enable(:annotation_condition_champs_public, procedure) }
        # the flags are cached beyond the transaction of the example
        after { Flipper.disable(:annotation_condition_champs_public, procedure) }

        it 'renders no template' do
          expect(subject).not_to have_selector('#condition-targets-template', visible: :all)
        end
      end
    end

    context 'private_type_de_champs' do
      let(:is_annotation) { true }

      it 'does not render public champs errors' do
        expect(subject).to have_selector("a", text: "private")
        expect(subject).to have_text("doit comporter au moins un champ répétable")
        expect(subject).not_to have_text("public")
      end
    end
  end
end
