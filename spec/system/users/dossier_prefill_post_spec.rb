# frozen_string_literal: true

describe 'Prefilling a dossier (with a POST request):', js: true do
  let(:password) { SECURE_PASSWORD }

  let(:public_type_de_champs) do
    [
      { type: :text },
      { type: :phone },
      { type: :siret },
      { type: :datetime },
      { type: :multiple_drop_down_list },
      { type: :epci },
      { type: :dossier_link },
      { type: :communes },
      { type: :address },
      { type: :repetition, children: [{ type: :text }, { type: :decimal_number }] },
    ]
  end
  let(:procedure) { create(:procedure, :for_individual, :published, public_type_de_champs:) }
  let(:dossier) { procedure.dossiers.last }
  let(:linked_dossier) { create(:dossier, :en_construction, procedure:) }
  let(:type_de_champs) { procedure.active_revision.public_root_type_de_champs }

  let(:type_de_champ_text) { type_de_champs[0] }
  let(:type_de_champ_phone) { type_de_champs[1] }
  let(:type_de_champ_siret) { type_de_champs[2] }
  let(:type_de_champ_datetime) { type_de_champs[3] }
  let(:type_de_champ_multiple_drop_down_list) { type_de_champs[4] }
  let(:type_de_champ_epci) { type_de_champs[5] }
  let(:type_de_champ_dossier_link) { type_de_champs[6] }
  let(:type_de_champ_commune) { type_de_champs[7] }
  let(:type_de_champ_address) { type_de_champs[8] }
  let(:type_de_champ_repetition) { type_de_champs[9] }

  let(:text_value) { "My Neighbor Totoro is the best movie ever" }
  let(:phone_value) { "invalid phone value" }
  let(:siret_value) { '41816609600051' }
  let(:datetime_value) { "2023-02-01T10:32" }
  let(:multiple_drop_down_list_values) {
    [
      type_de_champ_multiple_drop_down_list.drop_down_options.first,
      type_de_champ_multiple_drop_down_list.drop_down_options.last,
    ]
  }
  let(:epci_value) { ['01', '200029999'] }
  let(:commune_value) { ['01540', '01457'] }
  let(:commune_libelle) { 'Vonnas (01540)' }
  let(:address_value) { "20 Avenue de Ségur 75007 Paris" }
  let(:sub_type_de_champs_repetition) { procedure.active_revision.type_de_champ(type_de_champ_repetition.stable_id).flat_children }
  let(:text_repetition_libelle) { sub_type_de_champs_repetition.first.libelle }
  let(:integer_repetition_libelle) { sub_type_de_champs_repetition.second.libelle }
  let(:text_repetition_value) { "First repetition text" }
  let(:integer_repetition_value) { "42" }
  let(:dossier_link_value) { linked_dossier.id }
  let(:prenom_value) { 'Jean' }
  let(:nom_value) { 'Dupont' }
  let(:genre_value) { 'M.' }

  before do
    stub_request(:get, /https:\/\/entreprise.api.gouv.fr\/v4\/insee\/sirene\/etablissements\/#{siret_value}/)
      .to_return(status: 200, body: File.read('spec/fixtures/files/api_entreprise/etablissements.json'))
    allow(FranceConnectService).to receive(:enabled?).and_return(true)
  end

  scenario "the user get the URL of a prefilled orphan brouillon dossier" do
    dossier_url = create_and_prefill_dossier_with_post_request

    expect(dossier_url).to eq(commencer_path(procedure.path, prefill_token: dossier.prefill_token))
  end

  describe 'visit the dossier URL' do
    context 'when authenticated' do
      it_behaves_like "the user has got a prefilled dossier, owned by themselves" do
        let(:user) { create(:user, password: password) }

        before do
          visit "/users/sign_in"
          sign_in_with user.email, password

          visit create_and_prefill_dossier_with_post_request

          expect(page).to have_content('Vous avez un dossier prérempli')
          click_on 'Poursuivre mon dossier prérempli'
        end
      end
    end

    context 'when unauthenticated' do
      before { visit create_and_prefill_dossier_with_post_request }

      context 'when the user signs in with email and password' do
        it_behaves_like "the user has got a prefilled dossier, owned by themselves" do
          let(:user) { create(:user, password: password) }

          before do
            click_on "J’ai déjà un compte"
            sign_in_with user.email, password

            expect(page).to have_content('Vous avez un dossier prérempli')
            click_on 'Poursuivre mon dossier prérempli'
          end
        end
      end

      context 'when the user signs up with email and password' do
        it_behaves_like "the user has got a prefilled dossier, owned by themselves" do
          let(:user_email) { generate :user_email }
          let(:user) { User.find_by(email: user_email) }

          before do
            click_on "Créer un compte #{APPLICATION_NAME}"

            sign_up_with user_email, password
            expect(page).to have_content "nous avons besoin de vérifier votre adresse électronique #{user_email}"

            click_confirmation_link_for user_email
            expect(page).to have_content('Votre compte a bien été confirmé.')

            expect(page).to have_content('Vous avez un dossier prérempli')
            click_on 'Poursuivre mon dossier prérempli'
          end
        end
      end

      context 'when the user signs up with the email of an existing account' do
        before do
          click_on "Créer un compte #{APPLICATION_NAME}"
          sign_up_with user.email, password
        end

        context 'when the account is confirmed and the user signs in from the warning email' do
          it_behaves_like "the user has got a prefilled dossier, owned by themselves" do
            let(:user) { users.usager }

            before do
              click_procedure_sign_in_link_for user.email
              sign_in_with user.email, users.default_password

              expect(page).to have_content('Vous avez un dossier prérempli')
              click_on 'Poursuivre mon dossier prérempli'
            end
          end
        end

        context 'when the account is not confirmed yet' do
          it_behaves_like "the user has got a prefilled dossier, owned by themselves" do
            let(:user) { create(:user, password:, confirmed_at: nil) }

            before do
              click_confirmation_link_for user.email
              expect(page).to have_content('Votre compte a bien été confirmé.')

              expect(page).to have_content('Vous avez un dossier prérempli')
              click_on 'Poursuivre mon dossier prérempli'
            end
          end
        end

        context 'when the account signs in with FranceConnect from the warning email' do
          let(:user) { users.usager }

          before do
            create(:france_connect_information, user:, france_connect_particulier_id: 'existing_sub', email_france_connect: user.email)

            allow(FranceConnectService).to receive(:authorization_uri)
              .and_return([france_connect_callback_path(code: "c0d3", state: 'state'), 'state', 'nonce'])
            allow(FranceConnectService).to receive(:retrieve_user_informations)
              .and_return([{ 'sub' => 'existing_sub', 'email' => user.email, 'given_name' => 'Jean', 'family_name' => 'Dupont' }, 'id_token'])
          end

          scenario 'the prefilled dossier is attached to the account' do
            click_procedure_sign_in_link_for user.email
            page.find('.fr-connect').click

            expect(page).to have_content('Vous avez un dossier prérempli')
            expect(dossier.reload.user).to eq(user)
          end
        end
      end

      context 'when the user signs up with FranceConnect' do
        include EtablissementHelper

        let(:user) { User.last }
        let(:user_info) do
          {
            'sub' => 'blablabla',
            'given_name' => 'Prénom from FC',
            'family_name' => 'Nom from FC',
            'birthdate' => '20150821',
            'birthplace' => '1234',
            'birthcountry' => '12345',
            'gender' => 'M',
            'email' => 'EMAIL_from_fc@test.com',
          }
        end

        before do
          state, nonce = ['state', 'nonce']

          allow(FranceConnectService).to receive(:authorization_uri)
            .and_return([
              france_connect_callback_path(code: "c0d3", state:),
              state, nonce,
            ])

          allow(FranceConnectService).to receive(:retrieve_user_informations).and_return([user_info, 'id_token'])

          page.find('.fr-connect').click
          expect(page).to have_content("Choisissez votre adresse électronique de contact pour finaliser votre connexion")

          find('label', text: /Oui, utiliser .* comme adresse électronique de contact/).click

          click_on 'Valider'
          expect(page).to have_content('Vous avez un dossier prérempli')
          find('.fr-btn.fr-mb-2w', text: 'Poursuivre mon dossier prérempli', wait: 10).click
        end

        it "prefills dossier champs but not identity" do
          expect(dossier.user).to eq(user)

          expect(page).to have_current_path identite_dossier_path(procedure.dossiers.last)

          find('label', text: "Pour vous").click
          within('.individual-infos') do
            expect(page).to have_field('Prénom', with: "Prénom from FC", disabled: true)
            expect(page).to have_field('Nom', with: "Nom from FC", disabled: true)
          end
          within "#identite-form" do
            click_on 'Continuer'
          end

          expect(page).to have_current_path(brouillon_dossier_path(dossier))
          expect(page).to have_field(type_de_champ_text.libelle, with: text_value)
          expect(page).to have_field(type_de_champ_phone.libelle, with: phone_value)
          expect(page).to have_css('label', text: type_de_champ_phone.libelle)
          expect(page).to have_field(type_de_champ_siret.libelle, with: pretty_siret(siret_value))
          expect(page).to have_css('legend', text: type_de_champ_repetition.libelle)
          expect(page).to have_field(text_repetition_libelle, with: text_repetition_value)
          expect(page).to have_field(integer_repetition_libelle, with: integer_repetition_value)
          expect(page).to have_field(type_de_champ_datetime.libelle, with: datetime_value)
          expect(page).to have_css('legend', text: type_de_champ_multiple_drop_down_list.libelle)
          expect(page).to have_content(multiple_drop_down_list_values.first)
          expect(page).to have_content(multiple_drop_down_list_values.last)
          expect(page).to have_field("Le département de l’EPCI", with: epci_value.first)
          expect(page).to have_selector("option[value='#{epci_value.last}'][selected]")
          expect(page).to have_field(type_de_champ_dossier_link.libelle, with: dossier_link_value)
          expect(page).to have_field(type_de_champ_commune.libelle, with: commune_libelle)
          expect(page).to have_content(address_value.last)
          expect(page).to have_text("Recherche en cours pour le SIRET #{pretty_siret(siret_value)}")
        end
      end
    end
  end

  private

  def create_and_prefill_dossier_with_post_request
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.post api_public_v1_dossiers_path(procedure),
      headers: { "Content-Type" => "application/json" },
      params: {
        "champ_#{type_de_champ_text.to_typed_id_for_query}" => text_value,
        "champ_#{type_de_champ_phone.to_typed_id_for_query}" => phone_value,
        "champ_#{type_de_champ_siret.to_typed_id_for_query}" => siret_value,
        "champ_#{type_de_champ_repetition.to_typed_id_for_query}" => [
          {
            "champ_#{sub_type_de_champs_repetition.first.to_typed_id_for_query}": text_repetition_value,
            "champ_#{sub_type_de_champs_repetition.second.to_typed_id_for_query}": integer_repetition_value,
          },
        ],
        "champ_#{type_de_champ_datetime.to_typed_id_for_query}" => datetime_value,
        "champ_#{type_de_champ_multiple_drop_down_list.to_typed_id_for_query}" => multiple_drop_down_list_values,
        "champ_#{type_de_champ_epci.to_typed_id_for_query}" => epci_value,
        "champ_#{type_de_champ_dossier_link.to_typed_id_for_query}" => dossier_link_value,
        "champ_#{type_de_champ_commune.to_typed_id_for_query}" => commune_value,
        "champ_#{type_de_champ_address.to_typed_id_for_query}" => address_value,
        "identite_prenom" => prenom_value,
        "identite_nom" => nom_value,
        "identite_genre" => genre_value,
      }.to_json
    JSON.parse(session.response.body)["dossier_url"].gsub("http://www.example.com", "")
  end
end
