# frozen_string_literal: true

RSpec.describe Referentiels::MappingFormComponent, type: :component do
  let(:component) { described_class.new(referentiel:, type_de_champ:, procedure:) }
  let(:procedure) { create(:procedure, public_type_de_champs:) }
  let(:public_type_de_champs) { [{ type: :referentiel, referentiel: }] }
  let(:type_de_champ) { procedure.draft_revision.public_root_type_de_champs.first }
  let(:referentiel) { create(:api_referentiel, :exact_match) }

  describe 'render' do
    delegate :url_helpers, to: :routes
    delegate :routes, to: :application
    delegate :application, to: Rails

    before do
      render_inline(component)
    end

    context 'when referentiel is properly configured' do
      let(:referentiel) { create(:api_referentiel, :exact_match, :with_exact_match_response) }

      it 'table' do
        # thead
        expect(page).to have_selector("th", text: "Propriété")
        expect(page).to have_selector("th", text: "Exemple de donnée")
        expect(page).to have_selector("th", text: "Type de donnée")
        expect(page).to have_selector("th", text: "Utiliser la donnéepour préremplirun champ ouune annotation")
        expect(page).to have_selector("th", text: "Libellé de la donnée récupérée(pour l’affichage)")

        # tbody
        ["$.point.type", "$.point.coordinates", "$.shape.type"].each do |sample|
          expect(page).to have_selector("tr td:nth-child(1)", text: sample)
        end
        values = page.all("tr td:nth-child(2)").map(&:text).map(&:strip)
        ["Point", "[-0.570505392116188, 44.841034137099996]", "MultiPolygon"].each do |sample|
          expect(values).to include(sample)
        end

        # navigation
        expect(page).to have_selector("form[action=\"#{url_helpers.update_mapping_type_de_champ_admin_procedure_referentiel_path(procedure, type_de_champ.stable_id)}\"]")
        expect(page).to have_selector('input[type=submit][value="Étape suivante"]')
        expect(page).to have_selector("input[type=submit]")
      end

      context 'when referentiel is autocomplete' do
        let(:referentiel) { create(:api_referentiel, :with_autocomplete_response, :autocomplete) }

        it 'rendrs the back to edit link' do
          expect(page).to have_link("Étape précédente", href: url_helpers.autocomplete_configuration_admin_procedure_referentiel_path(procedure, type_de_champ.stable_id))
        end
      end
      context 'when referentiel is exact match' do
        it 'renders the autocomplete configuration link' do
          expect(page).to have_link("Étape précédente", href: url_helpers.edit_admin_procedure_referentiel_path(procedure, type_de_champ.stable_id))
        end
      end

      it 'cancels back to the champs list for a public champ' do
        expect(page).to have_link("Annuler", href: url_helpers.champs_admin_procedure_path(procedure, properties: type_de_champ.stable_id, tab: :options))
      end

      context 'when the champ is a private annotation' do
        let(:procedure) { create(:procedure, private_type_de_champs: [{ type: :referentiel, referentiel: }]) }
        let(:type_de_champ) { procedure.draft_revision.type_de_champs.find(&:referentiel?) }

        it 'cancels back to the annotations list' do
          expect(page).to have_link("Annuler", href: url_helpers.annotations_admin_procedure_path(procedure, properties: type_de_champ.stable_id, tab: :options))
        end
      end
    end
  end

  describe "value_to_type" do
    def convert_json_value_to_type(value:, property_name: "noop")
      component.send(:value_to_type, JSON.parse({ value: }.to_json)["value"], property_name)
    end

    it "simple json value to type symbol" do
      expect(convert_json_value_to_type(value: 1)).to eq(:integer_number)
      expect(convert_json_value_to_type(value: 1.1)).to eq(:decimal_number)
      expect(convert_json_value_to_type(value: true)).to eq(:boolean)
      expect(convert_json_value_to_type(value: false)).to eq(:boolean)
      expect(convert_json_value_to_type(value: "hello")).to eq(:string)
    end

    it "detects ISO8601 date as :date" do
      expect(convert_json_value_to_type(value: "2024-06-14")).to eq(:date)
    end

    it "does not detect invalid date as :date" do
      expect(convert_json_value_to_type(value: "martin", property_name: "$.records[0].fields.prenom")).to eq(:string)
      expect(convert_json_value_to_type(value: "2024-13-14")).to eq(:string)
      # do not take 31 juin example as the ruby parser allow
      # Time.new(2024, 6, 31) # => 2024-07-01
      # expect(convert_json_value_to_type(value: "2024-06-31")).to eq(:string)
      expect(convert_json_value_to_type(value: "2024-06-32")).to eq(:string)
    end

    it "does not detect embedded date in string as :date" do
      expect(convert_json_value_to_type(value: "RDV le 2024-06-14 à 10h")).to eq(:string)
    end

    it "detects ISO8601 datetime as :datetime" do
      expect(convert_json_value_to_type(value: "2024-06-14T12:34")).to eq(:datetime)
      expect(convert_json_value_to_type(value: "2024-06-14T12:34:56+02:00")).to eq(:datetime)
    end

    it "does not detect invalid date as :datetime" do
      expect(convert_json_value_to_type(value: "2024-13-14T25:34")).to eq(:string)
      expect(convert_json_value_to_type(value: "2024-06-31T25:34")).to eq(:string)
    end

    it "detects array of simple values as :array" do
      expect(convert_json_value_to_type(value: ["option1", "option2"])).to eq(:array)
      expect(convert_json_value_to_type(value: [1, 2, 3])).to eq(:array)
      expect(convert_json_value_to_type(value: [1.1, 2.2])).to eq(:array)
    end

    it "does not detect array of objects as :string" do
      expect(convert_json_value_to_type(value: [{ a: 1 }, { b: 2 }])).to eq(:string)
      expect(convert_json_value_to_type(value: [[1, 2], [3, 4]])).to eq(:string)
    end

    it "detects integer timestamp as :datetime if property name is date-like" do
      expect(convert_json_value_to_type(value: 1_600_000_000, property_name: "created_at")).to eq(:datetime)
      expect(convert_json_value_to_type(value: 2_000_000_000, property_name: "timestamp")).to eq(:datetime)
      expect(convert_json_value_to_type(value: 1_760_054_400, property_name: "timestamp")).to eq(:datetime)
      expect(convert_json_value_to_type(value: DateDetectionUtils::TIMESTAMP_MIN, property_name: "updated_at")).to eq(:datetime)
      expect(convert_json_value_to_type(value: DateDetectionUtils::TIMESTAMP_MAX, property_name: "end_date")).to eq(:datetime)
    end

    it "does not detect integer timestamp as :datetime if property name is not date-like" do
      expect(convert_json_value_to_type(value: 1, property_name: "count")).to eq(:integer_number)
      expect(convert_json_value_to_type(value: 2, property_name: "total")).to eq(:integer_number)
    end
  end
end
