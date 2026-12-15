# frozen_string_literal: true

RSpec.describe ProcedureDraftWarningComponent, type: :component do
  subject do
    render_inline(described_class.new(revision:, current_administrateur:, extra_class_names: "fr-mb-2w"))
  end

  let(:current_administrateur) { nil }

  context "when the revision is published" do
    let(:revision) { procedures.individual.published_revision }

    it { is_expected.not_to have_css(".fr-alert") }
  end

  context "when the procedure is a brouillon" do
    let(:revision) { procedures.brouillon.draft_revision }

    it "renders the warning for an applicant" do
      expect(subject).to have_css(".fr-alert.fr-alert--warning.fr-mb-2w")
      expect(subject).to have_css("h3", text: "Démarche en test")
      expect(subject).to have_css("p", text: /Cette démarche est actuellement en test\s+et cette page est réservée/)
      expect(subject).to have_css("p b", text: "supprimé à tout moment")
      expect(subject).to have_css("p", text: "Si ce lien vous a été communiqué")
      expect(subject).not_to have_text("Ne communiquez pas ce lien")
    end

    context "when the current administrateur owns the procedure" do
      let(:current_administrateur) { administrateurs.default }

      it "renders the warning for the administrateur" do
        expect(subject).to have_css("p", text: "Lorsque vous publierez la démarche")
        expect(subject).not_to have_text("Si ce lien vous a été communiqué")
      end
    end

    context "when the current administrateur does not own the procedure" do
      let(:current_administrateur) { administrateurs.blank }

      it { is_expected.to have_css("p", text: "Si ce lien vous a été communiqué") }
    end
  end

  context "when the revision is the draft of a published procedure" do
    let(:revision) { procedures.individual.draft_revision }
    let(:current_administrateur) { administrateurs.default }

    it "renders the warning for the administrateur" do
      expect(subject).to have_css("p", text: /Cette page permet de tester une nouvelle version de la démarche\s+et cette page/)
      expect(subject).to have_css("p", text: "mais le lien public de la démarche affiché dans votre tableau de bord administrateur")
    end
  end
end
