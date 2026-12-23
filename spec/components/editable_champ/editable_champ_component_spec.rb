# frozen_string_literal: true

describe EditableChamp::EditableChampComponent, type: :component do
  include ChampAriaLabelledbyHelper

  let(:procedure) { create(:procedure, public_type_de_champs:, private_type_de_champs:) }
  let(:public_type_de_champs) { [] }
  let(:private_type_de_champs) { [] }
  let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
  let(:champ) { (dossier.public_root_champs + dossier.private_root_champs).first }

  let(:component) { described_class.new(form: nil, champ:) }

  describe "editable_champ_controller" do
    let(:controllers) { [] }
    let(:data) { controllers.join(' ') }

    subject { component.send(:stimulus_controller) }

    context 'when an editable public champ' do
      let(:controllers) { ['autosave'] }
      let(:public_type_de_champs) { [{ type: :text }] }

      it { expect(subject).to eq(data) }
    end

    context 'when a repetition champ' do
      let(:public_type_de_champs) { [{ type: :repetition, children: [{ type: :text }] }] }

      it { expect(subject).to eq(nil) }
    end

    context 'when a carte champ' do
      let(:public_type_de_champs) { [{ type: :carte }] }

      it { expect(subject).to eq(nil) }
    end

    context 'when a private champ' do
      let(:private_type_de_champs) { [{ type: :text }] }

      it { expect(subject).to eq('autosave') }
    end

    context 'when a dossier is en_construction' do
      let(:controllers) { ['autosave'] }
      let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }

      context 'when a public dropdown champ' do
        let(:controllers) { ['autosave'] }
        let(:public_type_de_champs) { [{ type: :drop_down_list }] }

        it { expect(subject).to eq(data) }
      end

      context 'when a private dropdown champ' do
        let(:controllers) { ['autosave'] }
        let(:private_type_de_champs) { [{ type: :drop_down_list }] }

        it { expect(subject).to eq(data) }
      end
    end
  end

  describe "automatic hint" do
    let(:description) { "Description de l'admin" }
    let(:public_type_de_champs) { [{ type:, description: }] }

    before do
      ActionView::Base.empty.form_for(champ, url: '/') do |form|
        render_inline(described_class.new(form:, champ:))
      end
    end

    let(:describedby) { page.find_by_id(champ.describedby_id) }

    context "with an email champ" do
      let(:type) { :email }

      it "renders the hint after the description, outside the label, and describes the input with it" do
        expect(page).not_to have_css("label .fr-hint-text")
        expect(describedby.text.squish).to eq("Description de l'admin Exemple : adresse@mail.com")
        expect(page.find("input[type=email]")["aria-describedby"]).to eq("#{champ.describedby_id} #{champ.error_id(:value)}")
      end

      it "writes aria-describedby once" do
        # Parsed HTML keeps only the first duplicate attribute: count in the raw markup.
        input_tag = rendered_content[/<input[^>]*type="email"[^>]*>/]
        expect(input_tag.scan("aria-describedby=").size).to eq(1)
      end

      context "without description" do
        let(:description) { nil }

        it { expect(describedby.text.squish).to eq("Exemple : adresse@mail.com") }
      end
    end

    context "with a multiple choice champ rendered as checkboxes" do
      let(:type) { :multiple_drop_down_list }
      let(:description) { nil }

      it "renders the hint after the legend and names the fieldset with the legend then the hint" do
        expect(page.find("legend").text).not_to include("Vous pouvez sélectionner")
        expect(describedby.text).to include("Vous pouvez sélectionner un ou plusieurs choix.")

        labelledby = page.find("fieldset")["aria-labelledby"].split
        expect(labelledby).to eq([champ_fieldset_legend_id(champ), champ.describedby_id])
        expect(labelledby).to all(satisfy { page.has_css?("##{it}") })
      end
    end

    context "with an advanced formatted champ with regex indications" do
      let(:public_type_de_champs) do
        [{ type: :formatted, formatted_mode: "advanced", expression_reguliere: "\\d+", expression_reguliere_indications: "Des chiffres", description: }]
      end

      it "renders description and indications under a single id" do
        expect(page).to have_css("##{champ.describedby_id}", count: 1)
        expect(describedby.text.squish).to eq("Description de l'admin Des chiffres")
      end
    end
  end

  describe "fieldset champ on a brouillon with champ suggestions enabled" do
    let(:public_type_de_champs) { [{ type: :multiple_drop_down_list }] }

    before { enable_champ_matching(procedure) }

    it "names the fieldset without asking the not yet rendered champ component for the current user" do
      ActionView::Base.empty.form_for(champ, url: '/') do |form|
        render_inline(described_class.new(form:, champ:))
      end

      expect(page.find("fieldset")["aria-labelledby"].split).to eq([champ_fieldset_legend_id(champ), champ.describedby_id])
    end
  end

  describe "aria references" do
    let(:public_type_de_champs) { [{ type:, description: }] }
    let(:html) do
      ActionView::Base.empty.form_for(champ, url: '/') do |form|
        render_inline(described_class.new(form:, champ:))
      end
      Nokogiri::HTML.fragment(rendered_content)
    end

    def aria_ids(attribute)
      html.css("[#{attribute}]").flat_map { it[attribute].split }
    end

    def missing_ids
      (aria_ids("aria-describedby") + aria_ids("aria-labelledby")).uniq.reject { html.at_css("[id='#{it}']") }
    end

    [:text, :email, :integer_number, :date, :checkbox, :drop_down_list, :multiple_drop_down_list, :linked_drop_down_list, :pays, :siret, :dossier_link].each do |champ_type|
      context "with a #{champ_type} champ" do
        let(:type) { champ_type }

        context "without description" do
          let(:description) { nil }

          it { expect(missing_ids).to be_empty }
        end

        context "with a description" do
          let(:description) { "Description de l'admin" }

          it { expect(missing_ids).to be_empty }
        end
      end
    end

    context "with a repetition champ with a description" do
      let(:public_type_de_champs) { [{ type: :repetition, description: "Description de l'admin", children: [{ type: :text }] }] }

      it "names the fieldset with the legend then the description" do
        expect(missing_ids).to be_empty
        expect(html.at_css("fieldset")["aria-labelledby"].split.size).to eq(2)
      end
    end

    context "with a text champ without description" do
      let(:type) { :text }
      let(:description) { nil }

      it "describes the input with the messages group only" do
        expect(html.at_css("input[type=text]")["aria-describedby"]).to eq(champ.error_id(:value))
      end
    end
  end

  describe "#row_number_if_in_repetition" do
    subject { component.row_number_if_in_repetition }

    context "when champ is not a child" do
      let(:public_type_de_champs) { [{ type: :text }] }

      it "returns nil" do
        expect(subject).to be_nil
      end
    end

    context "when champ is a child but has more than 1 siblings" do
      let(:public_type_de_champs) do
        [{ type: :repetition, children: [{ type: :text }, { type: :text }] }]
      end

      let(:champ) { dossier.public_root_champs.find(&:repetition?).rows.first.flat_children.first }

      it "returns nil (because the number of the row is on the fieldset legend)" do
        expect(subject).to be_nil
      end
    end

    context "when champ is a child and alone in the repetition" do
      let(:public_type_de_champs) do
        [{ type: :repetition, children: [{ type: :text }] }]
      end

      context "on the first row" do
        let(:champ) { dossier.public_root_champs.find(&:repetition?).rows.first.flat_children.first }

        it do
          expect(component.row_number_if_in_repetition).to eq(1)
        end
      end

      context "when the champ is in the second row" do
        let(:champ) { dossier.public_root_champs.find(&:repetition?).rows.last.flat_children.first }

        it do
          expect(component.row_number_if_in_repetition).to eq(2)
        end
      end
    end
  end
end
