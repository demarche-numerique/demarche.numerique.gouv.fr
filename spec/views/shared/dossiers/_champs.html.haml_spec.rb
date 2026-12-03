# frozen_string_literal: true

describe 'shared/dossiers/champs', type: :view do
  let(:instructeur) { create(:instructeur) }
  let(:demande_seen_at) { nil }
  let(:profile) { "instructeur" }
  let(:procedure) { create(:procedure, public_type_de_champs:) }
  let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }

  before do
    view.extend DossierHelper
    view.extend DossierLinkHelper

    if profile == "instructeur"
      allow(view).to receive(:current_instructeur).and_return(instructeur)
    end
  end

  subject { render ViewableChamp::SectionComponent.new(champs: dossier.public_champs, demande_seen_at:, profile:) }

  context "there are some champs" do
    let(:public_type_de_champs) { [{ type: :checkbox }, { type: :header_section }, { type: :explication }, { type: :dossier_link }, { type: :textarea }, { type: :integer_number }] }
    let(:champ1) { dossier.public_root_champs[0] }
    let(:champ2) { dossier.public_root_champs[1] }
    let(:champ3) { dossier.public_root_champs[2] }
    let(:champ4) { dossier.public_root_champs[3] }
    let(:champ5) { dossier.public_root_champs[4] }
    let(:champ6) { dossier.public_root_champs[5] }

    before do
      champ1.update(value: 'true')
      champ4.update(value: dossier.id)
      champ5.update(value: "Some long text in a textarea.")
      champ6.update(value: 123)
    end

    it "renders titles and values of champs" do
      expect(subject).to include(champ1.libelle)
      expect(subject).to include('Oui')

      expect(subject).to have_css(".header-section")
      expect(subject).to include(champ2.libelle)

      expect(subject).to have_text(dossier.text_summary)

      expect(subject).to include(champ5.libelle)
      expect(subject).to include(champ5.value)
      expect(subject).to include(champ6.libelle)
      expect(subject).to include(champ6.value)
    end

    it "doesn't render explication champs" do
      expect(subject).not_to include(champ3.libelle)
    end
  end

  context "with a champ following a header section, outside of it" do
    let(:public_type_de_champs) { [{ type: :header_section, libelle: 'Section' }, { libelle: 'Dedans' }, { libelle: 'Après' }] }

    before do
      revision = dossier.revision
      section, _, after = revision.public_flat_type_de_champs
      revision.update_columns(type_de_champ_tree: revision.type_de_champ_tree.move(after.stable_id, parent: :public, after: section.stable_id))
      dossier.reload
    end

    it "renders the champs in the order of the form" do
      expect(dossier.public_champs.map(&:libelle)).to eq(['Section', 'Après'])
      expect(subject).to match(/Section.*Dedans.*Après/m)
    end
  end

  context "with auto-link" do
    let(:public_type_de_champs) { [{ type: :text }, { type: :textarea }] }
    let(:champ1) { dossier.public_root_champs.first }
    let(:champ2) { dossier.public_root_champs.second }

    before do
      champ1.update(value: 'https://github.com/tchak')
      champ2.update(value: "https://github.com/LeSim")
    end

    let(:link1) { '<a href="https://github.com/tchak" title="Nouvel onglet" target="_blank" rel="noopener external">https://github.com/tchak</a>' }
    let(:link2) { '<a href="https://github.com/LeSim" title="Nouvel onglet" target="_blank" rel="noopener external">https://github.com/LeSim</a>' }

    it "render links" do
      expect(subject).to include(link1)
      expect(subject).to include(link2)
    end
  end

  context "with a dossier champ, but we are not authorized to acces the dossier" do
    let(:public_type_de_champs) { [{ type: :dossier_link }] }

    before do
      dossier.champ_data.first.update(value: dossier.id)
    end

    it "renders the no-access modal trigger" do
      is_expected.to have_link("Dossier n° #{dossier.id}", href: "#modal-no-access-to-dossier-#{dossier.id}")
      is_expected.to have_text("Vous n’avez pas accès à ce dossier")
      is_expected.to have_text(dossier.text_summary)
    end

    it "emphasizes only the procedure and organisme names in the summary" do
      is_expected.to have_css("strong", text: dossier.procedure.libelle)
      is_expected.to have_css("strong", text: dossier.procedure.organisation_name)
      is_expected.to have_no_css("strong", text: "Dossier déposé le")
    end
  end

  context "with a dossier champ pointing to a deposited dossier" do
    let(:public_type_de_champs) { [{ type: :dossier_link }] }

    before do
      dossier.champs.first.update(value: linked_dossier.id)
    end

    context "when the viewer has access to the linked dossier" do
      let(:linked_dossier) { create(:dossier, :en_construction, procedure: create(:procedure, instructeurs: [instructeur])) }

      it "renders the enriched summary with the procedure in bold" do
        is_expected.to have_css("strong", text: linked_dossier.procedure.libelle)
        is_expected.to include("N° #{linked_dossier.id}")
      end
    end

    context "when the instructeur has no access to the linked dossier" do
      let(:linked_dossier) { create(:dossier, :en_construction) }

      it "renders the no-access component instead of the summary" do
        is_expected.to have_css("#modal-no-access-to-dossier-#{linked_dossier.id}", visible: false)
      end
    end
  end

  context "with a dossier_link champ shown as a data card" do
    let(:public_type_de_champs) { [{ type: :dossier_link }] }
    let(:nav_bar_profile) { :instructeur }
    let(:action_name) { "show" }
    let(:accessible_procedure) { create(:procedure, libelle: "Culture et Santé", organisation: "ARS La Réunion", instructeurs: [instructeur]) }
    let(:linked_dossier) { create(:dossier, :en_construction, procedure: accessible_procedure) }
    let(:value) { linked_dossier.id }
    let(:current_user) { instructeur.user }

    before do
      dossier.champs.first.update(value:)
      allow(view).to receive(:current_user).and_return(current_user)
      allow(view).to receive(:current_instructeur).and_return(instructeur)
      without_partial_double_verification do
        allow(view.controller).to receive_messages(nav_bar_profile:, action_name:)
      end
    end

    context "when the instructeur has access to the linked dossier" do
      before do
        dossier.champs.first.update!(value_json: {
          'submitted_on' => linked_dossier.depose_at.to_date.iso8601,
          'procedure_title' => 'Culture et Santé',
          'procedure_agency' => 'ARS La Réunion',
        })
        accessible_procedure.update!(libelle: "Nouvel intitulé", organisation: "Nouveau service")
      end

      it "renders the card with the source and the four rows in order instead of the sentence" do
        card = Capybara.string(subject).find(".external-champ")
        expect(card).to have_css(".source", text: "Source\u00A0:\u00A0#{APPLICATION_NAME}")
        expect(card.all("dt").map { it.text.strip }).to eq(["N° dossier", "Date de dépôt du dossier", "Intitulé de la démarche", "Service porteur de la démarche"])
        expect(card.all("dd").map { it.text.strip }).to eq(["Dossier n° #{linked_dossier.id}", linked_dossier.depose_at.to_date.strftime("%d/%m/%Y"), "Culture et Santé", "ARS La Réunion"])
        link = card.find_link("Dossier n° #{linked_dossier.id}", href: instructeur_dossier_path(accessible_procedure, linked_dossier))
        expect(link[:target]).to eq("_blank")
        expect(link[:title]).to eq("Dossier n° #{linked_dossier.id} — Nouvel onglet")
        is_expected.to have_no_text("déposé le")
      end
    end

    context "when printed" do
      let(:action_name) { "print" }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_link("N° #{linked_dossier.id}", href: instructeur_dossier_path(accessible_procedure, linked_dossier))
      end
    end

    context "when viewed by the usager owning the dossier" do
      let(:nav_bar_profile) { :user }
      let(:profile) { "usager" }
      let(:current_user) { linked_dossier.user }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_text("N° #{linked_dossier.id} - déposé le")
      end
    end

    context "when viewed by an expert" do
      let(:nav_bar_profile) { :expert }
      let(:profile) { "expert" }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_text("N° #{linked_dossier.id} - déposé le")
      end
    end

    context "when the instructeur has no access to the linked dossier" do
      let(:linked_dossier) { create(:dossier, :en_construction) }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_link("Dossier n° #{linked_dossier.id}", href: "#modal-no-access-to-dossier-#{linked_dossier.id}")
      end
    end

    context "when the linked dossier is a brouillon" do
      let(:linked_dossier) { create(:dossier, :brouillon, procedure: accessible_procedure) }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_text("Dossier en brouillon répondant à la démarche")
      end
    end

    context "when the linked dossier is expired" do
      let(:linked_dossier) { create(:dossier, :en_construction, :hidden_by_expired, procedure: accessible_procedure) }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_text("mais expiré le")
      end
    end

    context "when the linked dossier is hidden by the administration" do
      let(:linked_dossier) { create(:dossier, :en_construction, :hidden_by_administration, procedure: accessible_procedure) }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_text("mais supprimé le")
      end
    end

    context "when the linked dossier was purged" do
      let(:value) { create(:deleted_dossier, dossier_id: 999_999_999, procedure: accessible_procedure).dossier_id }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_text("n’existe plus")
      end
    end

    context "when no dossier matches the number" do
      let(:value) { 888_888_888 }

      it "keeps the sentence" do
        is_expected.to have_no_css(".external-champ")
        is_expected.to have_text("Pas de dossier associé")
      end
    end
  end

  context "with a dossier_link champ but without value" do
    let(:public_type_de_champs) { [{ type: :dossier_link, mandatory: false }] }

    before do
      dossier.champ_data.first.update(value: nil)
    end

    it { is_expected.not_to include("non saisi") }

    context 'when profile is usager' do
      let(:profile) { "usager" }
      it { is_expected.to include("non saisi (facultatif)") }
    end
  end

  context "with a piece justificative without value" do
    let(:public_type_de_champs) { [{ type: :piece_justificative, mandatory: false }] }

    before do
      dossier.champ_data.first.piece_justificative_file.purge
    end

    it { is_expected.not_to include("pièce justificative non saisie") }

    context 'when profile is usager' do
      let(:profile) { "usager" }
      it { is_expected.to include("pièce justificative non saisie (facultative)") }
    end
  end

  context "with seen_at" do
    let(:public_type_de_champs) { [{ type: :checkbox }] }
    let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:, depose_at: 1.day.ago.change(usec: 0)) }
    let(:champ1) { dossier.champ_data.first }

    context "with a demande_seen_at after champ value_updated_at" do
      let(:demande_seen_at) { champ1.value_updated_at + 1.hour }

      it { is_expected.not_to have_css(".fr-badge--new") }
    end

    context "with a demande_seen_at before champ value_updated_at" do
      let(:demande_seen_at) { champ1.value_updated_at - 1.hour }

      it { is_expected.to have_css(".fr-badge--new") }
    end

    context "with champ value_updated_at at depose_at" do
      let(:demande_seen_at) { champ1.value_updated_at - 1.hour }

      before do
        champ1.update_columns(value: 'false', value_updated_at: dossier.depose_at)
      end

      it { is_expected.not_to have_css(".fr-badge--new") }
    end
  end
end
