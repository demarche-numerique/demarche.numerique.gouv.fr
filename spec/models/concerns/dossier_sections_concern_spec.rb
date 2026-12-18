# frozen_string_literal: true

describe DossierSectionsConcern do
  describe '#auto_numbering_section_headers_for?' do
    let(:public_libelle) { "Infos" }
    let(:private_libelle) { "Infos Private" }
    let(:public_type_de_champs) { [{ type: :header_section, libelle: public_libelle }, { type: :header_section, libelle: "Details" }] }
    let(:private_type_de_champs) { [{ type: :header_section, libelle: private_libelle }, { type: :header_section, libelle: "Details Private" }] }

    let(:procedure) { create(:procedure, :for_individual, public_type_de_champs:, private_type_de_champs:) }
    let(:dossier) { create(:dossier, procedure: procedure) }

    let(:public_type_de_champ) { dossier.public_root_type_de_champs[1] }
    let(:private_type_de_champ) { dossier.private_root_type_de_champs[1] }

    context "with no section having number" do
      it do
        expect(dossier.auto_numbering_section_headers_for?(public_type_de_champ)).to eq(true)
        expect(dossier.auto_numbering_section_headers_for?(private_type_de_champ)).to eq(true)
      end
    end

    context "with public section having number" do
      let(:public_libelle) { "1 - infos" }
      it do
        expect(dossier.auto_numbering_section_headers_for?(public_type_de_champ)).to eq(false)
        expect(dossier.auto_numbering_section_headers_for?(private_type_de_champ)).to eq(true)
      end
    end

    context "with private section having number" do
      let(:private_libelle) { "1 - infos private" }
      it do
        expect(dossier.auto_numbering_section_headers_for?(public_type_de_champ)).to eq(true)
        expect(dossier.auto_numbering_section_headers_for?(private_type_de_champ)).to eq(false)
      end
    end

    context "header_section in a repetition are not auto-numbered" do
      let(:public_type_de_champs) { [{ type: :header_section, libelle: public_libelle }, { type: :repetition, mandatory: true, children: [{ type: :header_section, libelle: "Enfant" }, { type: :text }] }] }

      let(:public_type_de_champ) { dossier.public_root_type_de_champs[1].flat_children.first }

      context "with parent section having headers with number" do
        let(:public_libelle) { "1. Infos" }
        it { expect(dossier.auto_numbering_section_headers_for?(public_type_de_champ)).to eq(false) }
      end

      context "with parent section having headers without number" do
        let(:public_libelle) { "infos" }
        it { expect(dossier.auto_numbering_section_headers_for?(public_type_de_champ)).to eq(false) }
      end
    end
  end

  describe '#index_for_section_header' do
    include Logic
    let(:number_stable_id) { 99 }
    let(:type_de_champs) do
      [
        { type: :header_section, libelle: "Infos" },
        { type: :integer_number, stable_id: number_stable_id },
        { type: :header_section, libelle: "Details", condition: ds_eq(champ_value(99), constant(5)) },
        { type: :header_section, libelle: "Conclusion" },
      ]
    end

    let(:procedure) { create(:procedure, :for_individual, public_type_de_champs: type_de_champs) }
    let(:dossier) { create(:dossier, procedure: procedure) }

    let(:headers) { dossier.revision.public_root_type_de_champs.filter(&:header_section?) }

    let(:number_value) { nil }

    before do
      dossier.champ_data.find { _1.stable_id == number_stable_id }&.update(value: number_value)
      dossier.reload
    end

    context "when there are invisible sections" do
      it "index accordingly header sections" do
        expect(dossier.index_for_section_header(headers[0])).to eq("1")
        expect(dossier.champ(headers[1].public_id(nil))).not_to be_visible
        expect(dossier.index_for_section_header(headers[2])).to eq("2")
      end
    end

    context "when all headers are visible" do
      let(:number_value) { 5 }
      it "index accordingly header sections" do
        expect(dossier.index_for_section_header(headers[0])).to eq("1")
        expect(dossier.champ(headers[1].public_id(nil))).to be_visible
        expect(dossier.index_for_section_header(headers[1])).to eq("2")
        expect(dossier.index_for_section_header(headers[2])).to eq("3")
      end
    end

    context "with nested levels" do
      let(:type_de_champs) {
        [
          { type: :header_section, libelle: "Identité", level: 1 },
          { type: :header_section, libelle: "État civil", level: 2 },
          { type: :header_section, libelle: "Coordonnées", level: 2 },
          { type: :header_section, libelle: "Justificatifs", level: 1 },
          { type: :header_section, libelle: "Pièce d'identité", level: 2 },
        ]
      }

      it "numbers headers hierarchically and resets sub-counters" do
        expect(dossier.index_for_section_header(headers[0])).to eq("1")
        expect(dossier.index_for_section_header(headers[1])).to eq("1.1")
        expect(dossier.index_for_section_header(headers[2])).to eq("1.2")
        expect(dossier.index_for_section_header(headers[3])).to eq("2")
        expect(dossier.index_for_section_header(headers[4])).to eq("2.1")
      end
    end

    context "with three levels of nesting" do
      let(:type_de_champs) {
        [
          { type: :header_section, libelle: "Niveau 1", level: 1 },
          { type: :header_section, libelle: "Niveau 2 a", level: 2 },
          { type: :header_section, libelle: "Niveau 3 a", level: 3 },
          { type: :header_section, libelle: "Niveau 3 b", level: 3 },
          { type: :header_section, libelle: "Niveau 2 b", level: 2 },
        ]
      }

      it "produces 1, 1.1, 1.1.1, 1.1.2, 1.2" do
        expect(dossier.index_for_section_header(headers[0])).to eq("1")
        expect(dossier.index_for_section_header(headers[1])).to eq("1.1")
        expect(dossier.index_for_section_header(headers[2])).to eq("1.1.1")
        expect(dossier.index_for_section_header(headers[3])).to eq("1.1.2")
        expect(dossier.index_for_section_header(headers[4])).to eq("1.2")
      end
    end

    context "with an invisible sub-section" do
      let(:type_de_champs) {
        [
          { type: :header_section, libelle: "Visible parent", level: 1 },
          { type: :header_section, libelle: "Invisible enfant", level: 2, condition: ds_eq(champ_value(number_stable_id), constant(5)) },
          { type: :integer_number, stable_id: number_stable_id },
          { type: :header_section, libelle: "Visible enfant", level: 2 },
        ]
      }

      it "skips invisible sub-headers in the hierarchical numbering" do
        expect(dossier.index_for_section_header(headers[0])).to eq("1")
        expect(dossier.champ(headers[1].public_id(nil))).not_to be_visible
        expect(dossier.index_for_section_header(headers[1])).to be_nil
        expect(dossier.index_for_section_header(headers[2])).to eq("1.1")
      end
    end

    context "with a visible sub-section of an invisible section" do
      let(:type_de_champs) {
        [
          { type: :integer_number, stable_id: number_stable_id },
          { type: :header_section, libelle: "Visible", level: 1 },
          { type: :header_section, libelle: "Invisible", level: 1, condition: ds_eq(champ_value(number_stable_id), constant(5)) },
          { type: :header_section, libelle: "Visible enfant", level: 2 },
        ]
      }

      it "has no number: it is hidden with its section" do
        expect(dossier.champ(headers[1].public_id(nil))).not_to be_visible
        expect(dossier.index_for_section_header(headers[2])).to be_nil
      end

      context "on a procedure where the condition of a header section hides its title only" do
        let(:procedure) { create(:procedure, :for_individual, section_conditions_enabled: false, public_type_de_champs: type_de_champs) }

        it "numbers it after the visible sections before, as the form does" do
          expect(dossier.champ(headers[1].public_id(nil))).not_to be_visible
          expect(dossier.index_for_section_header(headers[2])).to eq("1.1")
        end
      end
    end
  end
end
