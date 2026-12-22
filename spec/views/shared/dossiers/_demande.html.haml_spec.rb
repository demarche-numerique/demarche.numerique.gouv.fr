# frozen_string_literal: true

describe 'shared/dossiers/demande', type: :view do
  let(:current_instructeur) { create(:instructeur) }
  let(:individual) { nil }
  let(:etablissement) { nil }
  let(:procedure) { create(:procedure, :published) }
  let(:dossier) { create(:dossier, :en_construction, procedure: procedure, etablissement: etablissement, individual: individual) }

  before do
    sign_in(current_instructeur.user)
  end

  subject { render 'shared/dossiers/demande', dossier: dossier, demande_seen_at: nil, profile: 'usager' }

  context 'when dossier was created by an etablissement' do
    let(:etablissement) { create(:etablissement) }

    it 'renders the etablissement infos' do
      expect(subject).to include(etablissement.entreprise_raison_sociale)
      expect(subject).to include(etablissement.entreprise_siret_siege_social)
      expect(subject).to include(etablissement.entreprise_forme_juridique)
    end

    context 'and entreprise is an association' do
      let(:etablissement) { create(:etablissement, :is_association) }

      it 'renders the association infos' do
        expect(subject).to include(etablissement.association_rna)
        expect(subject).to include(etablissement.association_titre)
        expect(subject).to include(etablissement.association_objet)
      end
    end
  end

  context 'when the dossier only has an unverified SIRET' do
    let(:procedure) { procedures.entreprise }
    let(:dossier) { create(:dossier, :en_construction, procedure:) }

    before { dossier.create_demandeur_siret!(siret: '30613890001294', external_state: 'degraded') }

    it 'shows the SIRET and lets the usager change it' do
      expect(subject).to include('306 138 900 01294')
      expect(subject).to include(siret_dossier_path(dossier))
    end

    context 'when the token of the procedure is rejected' do
      before { dossier.procedure.update!(api_entreprise_token_rejected_at: Time.current) }

      it 'does not promise the data within a few hours' do
        expect(subject).to include('Les informations sur lʼentreprise nʼont pas pu être récupérées')
      end
    end
  end

  context 'when dossier was created by an individual' do
    let(:individual) { build(:individual) }

    it 'renders the individual identity infos' do
      expect(subject).to include(individual.gender)
      expect(subject).to include(individual.nom)
      expect(subject).to include(individual.prenom)
      expect(subject).to include(I18n.l(individual.birthdate, format: :long))
      expect(subject).to have_css('#edit_requester_identity')
    end

    context 'when the identity comes whole from the FranceConnect+ identity bound to the dossier' do
      let(:procedure) { create(:procedure, :for_individual, :published, france_connect_plus_required: true, for_tiers_enabled: false) }
      let(:user) { create(:user) }
      let(:individual) { Individual.from_france_connect(build(:france_connect_information)) }
      let(:dossier) do
        create(:france_connect_information, user:, france_connect_particulier_id: 'fc_sub', family_name: 'MARTIN')
        create(:france_connect_information, user:, france_connect_particulier_id: 'fc_plus_sub')
        create(:dossier, :en_construction, user:, procedure:, individual:, france_connect_plus_sub: 'fc_plus_sub')
      end

      it 'renders the identity without an edit link' do
        expect(subject).to include(individual.nom)
        expect(subject).not_to have_css('#edit_requester_identity')
      end

      it 'keeps the edit link during a pending correction, which the identity form resolves' do
        create(:dossier_correction, dossier:)

        expect(subject).to have_css('#edit_requester_identity')
      end
    end
  end

  context 'when the dossier has champs' do
    let(:procedure) { create(:procedure, :published, :with_type_de_champ) }

    it 'renders the champs' do
      dossier.public_root_champs.each do |champ|
        expect(subject).to include(champ.libelle)
      end
    end
  end

  context 'when the applicant deleted their account' do
    let(:dossier) { dossiers.accepte }

    before { dossier.update_columns(user_id: nil, deleted_user_email_never_send: 'parti@exemple.fr') }

    it 'renders a dossier submitted with FranceConnect' do
      dossier.update_columns(submitted_with_france_connect: true)

      expect(subject).to include('parti@exemple.fr')
      expect(subject).to include('Le dossier a été déposé par un compte authentifié par FranceConnect.')
    end

    it 'renders a dossier submitted with ProConnect' do
      dossier.update_columns(submitted_with_pro_connect: true)

      expect(subject).to include('parti@exemple.fr')
      expect(subject).to include('Le dossier a été déposé par un compte authentifié par ProConnect.')
    end
  end

  context 'when a champ is freshly build' do
    let(:procedure) { create(:procedure, :published, :with_type_de_champ) }
    before do
      dossier.public_root_champs.first.destroy
    end

    it 'renders without error' do
      procedure.active_revision.type_de_champs.each do |tdc|
        expect(subject).to include(tdc.libelle)
      end
    end
  end
end
