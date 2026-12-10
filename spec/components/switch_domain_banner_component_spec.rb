# frozen_string_literal: true

require "rails_helper"

RSpec.describe SwitchDomainBannerComponent, type: :component do
  let(:app_host_legacy) { "demarches-simplifiees.fr" }
  let(:app_host) { "demarche.numerique.gouv.fr" }
  let(:request_host) { app_host }

  let(:user) { users.usager }
  let(:request_host) { app_host_legacy }
  let(:path) { "/" }

  before do
    allow(Current).to receive(:host).and_return(request_host)
    stub_const("ApplicationHelper::APP_HOST_LEGACY", app_host_legacy)
    stub_const("ApplicationHelper::APP_HOST", app_host)

    Flipper.enable(:switch_domain)
  end

  after do
    Flipper.disable(:switch_domain)
  end

  subject(:rendered) do
    with_request_url path, host: request_host do
      render_inline(described_class.new(user: user))
    end
  end

  context "when request is already on APP_HOST" do
    let(:request_host) { app_host }

    it "does not render the banner" do
      expect(rendered.to_html).to be_empty
    end
  end

  context "when a signed-in user is on APP_HOST_LEGACY" do
    it "renders a closable notice inviting to follow the link" do
      expect(rendered).to have_css(".fr-notice.fr-notice--info[data-notice-name='switch-domain'][data-controller='dsfr-notice']")
      expect(rendered).to have_css(".fr-notice__title", text: "demarches-simplifiees.fr s’appelle maintenant demarche.numerique.gouv.fr. Suivez ce lien pour vous connecter à la nouvelle adresse.", normalize_ws: true)
      expect(rendered).to have_button("Masquer le message")
      expect(rendered).not_to have_css("#banner_auto_switch_error")
      expect(rendered).not_to have_css("script", visible: :all)
    end
  end

  context "when a signed-out user is on APP_HOST_LEGACY" do
    let(:user) { nil }

    it "renders the auto switch script and a hidden network error" do
      expect(rendered).to have_css("span#banner_auto_switch_error.hidden", text: "Nous avons détecté une erreur réseau", visible: :all)
      expect(rendered).not_to have_text("Suivez ce lien")
      expect(rendered.to_html).to include(%{const hintUrl = "http://demarche.numerique.gouv.fr/favicon.ico"})
      expect(rendered.to_html).to include(%{window.location = "http://demarche.numerique.gouv.fr/";})
      expect(rendered).not_to have_css("form", visible: :all)
    end
  end

  describe "URL generation" do
    let(:path) { "/admin/procedures" }
    let(:request_host) { app_host_legacy }

    it "generate an url to the new domain" do
      expect(rendered.to_html).to have_link("demarche.numerique.gouv.fr", href: "http://demarche.numerique.gouv.fr/admin/procedures")
      expect(rendered.to_html).not_to include("window.location")
      expect(rendered.to_html).to include("Suivez ce lien")
    end

    context "when a stored location exists" do
      before do
        allow_any_instance_of(ApplicationController).to receive(:get_stored_location_for)
          .with(:user).and_return("/procedures/123/dossiers")
      end

      it "uses the stored location in the redirect URL" do
        expect(rendered.to_html).to have_link("demarche.numerique.gouv.fr",
          href: "//demarche.numerique.gouv.fr/procedures/123/dossiers")
      end
    end

    context "when the stored location contains a quote and the user is signed out" do
      let(:user) { nil }

      before do
        allow_any_instance_of(ApplicationController).to receive(:get_stored_location_for)
          .with(:user).and_return(%{/procedures/1/avis/l'avis "1"</script>})
      end

      it "writes the redirect URL as a JS string literal" do
        expect(rendered.to_html).to include(%{window.location = "//demarche.numerique.gouv.fr/procedures/1/avis/l'avis \\"1\\"\\u003c/script\\u003e";})
      end
    end
  end
end
