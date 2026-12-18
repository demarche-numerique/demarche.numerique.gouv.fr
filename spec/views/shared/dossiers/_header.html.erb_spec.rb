# frozen_string_literal: true

describe 'dossiers/show/header', type: :view do
  let(:procedure) { create(:procedure, :published, :discarded) }
  let(:dossier) { create(:dossier, state: "brouillon", procedure: procedure) }
  let(:user) { dossier.user }

  before do
    sign_in user
  end

  subject! { render 'shared/dossiers/header', dossier: dossier }

  context "when the procedure is discarded with a dossier en brouillon" do
    it 'affiche que la démarche est supprimée' do
      expect(rendered).to have_text("La démarche liée à votre dossier est supprimée")
      expect(rendered).to have_text("Vous pouvez toujours consulter votre dossier, mais il ne sera pas traité par l’administration")
    end

    it 'cannot download the dossier' do
      expect(rendered).not_to have_text("Tout le dossier")
    end
  end

  context "when the procedure is closed with a dossier en brouillon" do
    let(:procedure) { create(:procedure, :closed) }

    it 'affiche que la démarche est close' do
      expect(rendered).to have_text("La démarche liée à votre dossier est close")
      expect(rendered).to have_text("Vous pouvez toujours consulter votre dossier, mais il ne sera pas traité par l’administration")
    end

    it 'cannot download the dossier' do
      expect(rendered).not_to have_text("Tout le dossier")
    end
  end

  context "when user is invited" do
    context "when the procedure is closed with a dossier en construction" do
      let(:procedure) { create(:procedure, :closed) }
      let(:dossier) { create(:dossier, :en_construction, procedure: procedure) }
      let(:user) { create(:user) }

      before do
        create(:invite, user: user, dossier: dossier)
      end

      it "n’affiche pas de banner" do
        expect(rendered).not_to have_text("La démarche liée à votre dossier est close")
      end

      it 'can not download the dossier' do
        expect(rendered).not_to have_text("Tout le dossier")
      end
    end
  end

  describe "identity edit" do
    context "when the identity is individual" do
      let(:procedure) { create(:procedure, for_individual: true) }
      let(:dossier) { create(:dossier, :with_individual, state: "brouillon", procedure: procedure) }

      it "display identity with an edit link" do
        expect(rendered).to have_text(/Nom\s+#{dossier.individual.nom}/)
        expect(rendered).to have_link("Modifier l’identité")
      end
    end

    context "when the identity comes whole from the FranceConnect+ identity bound to the dossier" do
      let(:procedure) { create(:procedure, :for_individual, :published, france_connect_plus_required: true, for_tiers_enabled: false) }
      let(:user) { create(:user) }
      let(:individual) { Individual.from_france_connect(build(:france_connect_information)) }
      let(:dossier) do
        create(:france_connect_information, user:, france_connect_particulier_id: 'fc_sub', family_name: 'MARTIN')
        create(:france_connect_information, user:, france_connect_particulier_id: 'fc_plus_sub')
        create(:dossier, user:, procedure:, individual:, france_connect_plus_sub: 'fc_plus_sub')
      end

      it "displays the identity without an edit link" do
        expect(rendered).to have_text(/Nom\s+DUBOIS/)
        expect(rendered).not_to have_link("Modifier l’identité")
      end

      context "when the dossier holds another identity, typed or from a previous owner" do
        let(:individual) { build(:individual, nom: 'MARTIN') }

        it { expect(rendered).to have_link("Modifier l’identité") }
      end

      context "when the dossier is not bound to a FranceConnect+ identity yet, as after a transfer" do
        let(:dossier) do
          create(:france_connect_information, user:, france_connect_particulier_id: 'fc_plus_sub')
          create(:dossier, user:, procedure:, individual:)
        end

        it { expect(rendered).to have_link("Modifier l’identité") }
      end

      context "when the procedure asks for the birthdate" do
        let(:procedure) { create(:procedure, :for_individual, :published, france_connect_plus_required: true, for_tiers_enabled: false, ask_birthday: true) }

        it { expect(rendered).to have_link("Modifier l’identité") }
      end

      context "when the procedure lets the usager apply for someone else" do
        let(:procedure) { create(:procedure, :for_individual, :published, france_connect_plus_required: true) }

        it { expect(rendered).to have_link("Modifier l’identité") }
      end
    end

    context "when the identity is an enterprise" do
      let(:procedure) { create(:procedure, for_individual: false) }
      let(:dossier) { create(:dossier, :with_entreprise, state: "brouillon", procedure: procedure) }

      it "display short identity with an edit siret link" do
        expect(rendered).to have_text(/Dénomination\s+#{dossier.etablissement.entreprise_raison_sociale}/)
        expect(rendered).not_to have_text("Numéro de TVA")
        expect(rendered).to have_link("Modifier le SIRET")
      end
    end
  end
end
