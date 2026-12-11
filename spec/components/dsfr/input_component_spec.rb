# frozen_string_literal: true

require "rails_helper"

RSpec.describe Dsfr::InputComponent, type: :component do
  def render_with_form(attribute:, **component_options)
    cmp = nil
    ActionView::Base.empty.form_with(model: procedure, url: "/fake") do |form|
      cmp = described_class.new(form:, attribute:, **component_options)
    end
    render_inline(cmp).to_html
  end

  let(:procedure) { build_stubbed(:procedure) }

  context "with a password_field whose attribute has a dedicated aria_label translation" do
    let(:html) { render_with_form(attribute: :api_entreprise_token, input_type: :password_field, required: false) }

    it "uses the attribute-specific aria_label" do
      expect(html).to include('aria-label="Afficher le jeton API Entreprise"')
      expect(html).not_to include("translation_missing")
    end
  end

  context "when the attribute of an object that is not a champ has an error" do
    let(:user) { User.new(email: "pas-un-email@exemple").tap { it.errors.add(:email, :invalid) } }
    let(:html) do
      cmp = nil
      ActionView::Base.empty.form_with(model: user, url: "/fake") do |form|
        cmp = described_class.new(form:, attribute: :email, input_type: :email_field)
      end
      Nokogiri::HTML.fragment(render_inline(cmp).to_html)
    end
    let(:input) { html.at_css("input#user_email") }

    it "links the input to the error message and flags it as invalid" do
      expect(input["aria-describedby"]).to eq(html.at_css(".fr-error-text")["id"])
      expect(input["aria-invalid"]).to eq("true")
    end

    it "keeps aria-invalid out of the React props, whose schema rejects unknown keys" do
      cmp = nil
      ActionView::Base.empty.form_with(model: user, url: "/fake") do |form|
        cmp = described_class.new(form:, attribute: :email, input_type: :email_field)
      end
      expect(cmp.send(:react_input_opts)).not_to have_key(:'aria-invalid')
    end
  end

  context "when the attribute has no error" do
    let(:html) { Nokogiri::HTML.fragment(render_with_form(attribute: :libelle)) }

    it "does not flag the input as invalid" do
      expect(html.at_css("input")["aria-invalid"]).to be_nil
    end
  end

  context "when the object has a description" do
    let(:procedure) { build_stubbed(:procedure, description: "Une description") }
    let(:html) { Nokogiri::HTML.fragment(render_with_form(attribute: :libelle)) }

    it "does not describe the input with an element that is not rendered" do
      expect(html.at_css("input")["aria-describedby"]).to be_nil
    end
  end

  context "with a describedby slot" do
    let(:html) do
      cmp = nil
      ActionView::Base.empty.form_with(model: procedure, url: "/fake") do |form|
        cmp = described_class.new(form:, attribute: :libelle)
      end
      Nokogiri::HTML.fragment(render_inline(cmp) { it.with_describedby { "Une précision" } }.to_html)
    end

    it "describes the input with the slot content" do
      describedby = html.at_css("input")["aria-describedby"]
      expect(html.at_css("[id='#{describedby}']").text).to include("Une précision")
    end
  end

  context "with a password_field whose attribute has no dedicated aria_label translation" do
    let(:html) { render_with_form(attribute: :libelle, input_type: :password_field, required: false) }

    it "falls back to the default aria_label without leaking a missing-translation span" do
      expect(html).to include('aria-label="Afficher"')
      expect(html).not_to include("translation_missing")
    end
  end
end
