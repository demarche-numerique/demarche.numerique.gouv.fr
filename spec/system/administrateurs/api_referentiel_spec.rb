# frozen_string_literal: true

describe 'Referentiel API:' do
  let_it_be(:zone) { create(:zone) }
  let_it_be(:user) { create(:user) }
  let_it_be(:administrateur) { create(:administrateur, user:) }
  let_it_be(:instructeur) { administrateur.instructeur }
  let_it_be(:service) { create(:service, administrateur:) }
  let!(:procedure) { create(:procedure, :for_individual, public_type_de_champs:, private_type_de_champs:, zones: [zone], service:, administrateurs: [administrateur], instructeurs: [instructeur]) }
  let(:referentiel_stable_id) { 21 }
  let(:prefill_text_stable_id) { 42 }
  let(:public_type_de_champs) { [] }
  let(:private_type_de_champs) { [] }

  # the configuration of a referentiel opens from the options of its champ
  def configure_referentiel(libelle)
    open_champ_properties(libelle, tab: 'Options')
    click_on('Configurer le champ')
  end

  before do
    login_as instructeur.user, scope: :user
  end

  context 'edges cases' do
    let(:public_type_de_champs) do
      [
        { type: :referentiel, libelle: "qu’importe" },
      ]
    end

    before { visit champs_admin_procedure_path(procedure) }

    scenario 'Setup as admin, invalid url validation and auth checkbox state', js: true do
      configure_referentiel('qu’importe')
      expect(page).to have_unchecked_field("Ajouter une méthode d’authentification")

      fill_in_tiptap_url('http://google.com')

      aggregate_failures 'invalid url errors' do
        expect(page).to have_content('Seuls les domaines se terminant par .gouv.fr sont automatiquement autorisés')
        expect(page).to have_content('doit commencer par https://')
        expect(page).to have_content('doit contenir au moins un paramètre dynamique (tag)')
        expect(page).to have_content('doit être autorisée par notre équipe.')
      end
      expect(page).to have_unchecked_field("Ajouter une méthode d’authentification")

      fill_in_tiptap_url('https://rnb-api.beta.gouv.fr/api/alpha/buildings/')
      insert_tiptap_tag("Valeur saisie par l’usager", insert_after: '/')

      expect(page).to have_content('Attention si vous appelez une API qui renvoie de la donnée personnelle, vous devez en informer votre DPO.')
    end
  end

  context 'when user fill in public_type_de_champs' do
    context 'when referentiel is exact match and prefill public_type_de_champs' do
      let(:prefill_boolean_stable_id) { 84 }
      let(:prefill_repetition_children_stable_id) { 168 }
      let(:public_type_de_champs) do
        [
          { type: :referentiel, libelle: 'Numero de bâtiment', stable_id: referentiel_stable_id },
          { type: :textarea, libelle: 'un autre champ' },
          { type: :text, libelle: 'prefill with $.statut', stable_id: prefill_text_stable_id },
          { type: :checkbox, libelle: 'prefill with $.is_active', stable_id: prefill_boolean_stable_id },
          {
            type: :repetition,
            libelle: "repetition",
            mandatory: false,
            children: [
              { type: :text, libelle: 'prefill with $.addresses[0].street', stable_id: prefill_repetition_children_stable_id },
            ],
          },
        ]
      end
      scenario 'Setup as admin, fill in as user, view it as instructeur', js: true, vcr: true do
        visit champs_admin_procedure_path(procedure)
        configure_referentiel('Numero de bâtiment')

        # configure connection
        VCR.use_cassette('referentiel/rnb_as_admin') do
          fill_in_tiptap_url('https://rnb-api.beta.gouv.fr/api/alpha/buildings/')
          insert_tiptap_tag("Valeur saisie par l’usager", insert_after: '/')
          wait_for_tiptap_test_data_fields
          find("input[name='referentiel[test_data_tiptap][{query}]']").fill_in(with: "PG46YY6YWCX8")
          find('label[for="referentiel_mode_exact_match"]').click
          fill_in("Indications à fournir à l’usager concernant le format de saisie attendu", with: "Saisir votre numero de bâtiment")
          click_on('Étape suivante')
          wait_until { Referentiel.count == 1 }
          expect(page).to have_content("Pré remplissage des champs et/ou affichage des données récupérées")
        end
        # check response and configure mapping
        click_on("Afficher la réponse récupérée à partir de la requête configurée")
        expect(page).to have_content("PG46YY6YWCX8") # check api was called

        #
        # map prefilled champs
        #
        custom_check("status")
        custom_check('is_active')
        custom_check('addresses-0-street')

        ## fill a custom libelle to display to user
        fill_in("type_de_champ_referentiel_mapping__.point.coordinates_libelle", with: "Coordonées du point")
        fill_in("type_de_champ_referentiel_mapping__.point.type_libelle", with: "Type de point")

        # submit and check values
        click_on('Étape suivante')
        expect(page).to have_content("La configuration du mapping a bien été enregistrée")
        referentiel_tdc = Referentiel.first.type_de_champs.first
        expect(referentiel_tdc.referentiel_mapping.dig("$.status", "prefill")).to eq("1")
        expect(referentiel_tdc.referentiel_mapping.dig("$.is_active", "prefill")).to eq("1")

        ##
        # choose prefill stable ids
        ###
        expect(page).to have_content("$.status")
        page.find("select[name='type_de_champ[referentiel_mapping][$.status][prefill_stable_id]']")
          .select('prefill with $.statut')
        # one boolean champ, nothing to select
        expect(page).to have_content("$.is_active")
        # choose another stable than the default one for the repetition
        expect(page).to have_content("$.addresses[0].street")
        page.find("select[name='type_de_champ[referentiel_mapping][$.addresses{0}.street][prefill_stable_id]']")
          .select('repetition - prefill with $.addresses[0].street')
        ##
        # choose display_usager display_instructeur
        ###
        # choose string value for usager and instructeur
        custom_check('point-type-display_usager')
        custom_check('point-type-display_instructeur')
        # choose array values only for usager
        custom_check('point-coordinates-display_usager')
        # choose string value only instructeur
        custom_check('shape-type-display_instructeur')
        click_on("Valider")

        wait_until { referentiel_tdc.reload .referentiel_mapping.dig("$.status", "prefill_stable_id").present? }
        # back to champs and check it's considered as configured
        expect(page).to have_css('.type-de-champ-card .fr-message--info', text: 'Référentiel configuré')
        # on the options it was configured from
        expect(page).to have_css('#type-de-champ-drawer [role=tab][aria-selected=true]', text: 'Options', visible: true)

        # check referentiel deep option exists
        expect(referentiel_tdc.referentiel_mapping.dig("$.status", "prefill_stable_id").to_s).to eq(prefill_text_stable_id.to_s)
        expect(referentiel_tdc.referentiel_mapping.dig("$.is_active", "prefill_stable_id").to_s).to eq(prefill_boolean_stable_id.to_s)

        publish(procedure)

        # start a dossier
        commencer(procedure)

        # fill in champ
        fill_in("Numero de bâtiment", with: "okokok")
        fill_in("un autre champ", with: "focus out for autosave")
        # update champ should not trigger an error and render a feedback
        expect(page).to have_content("Recherche en cours.")

        # but submitting before API response was fetched should trigger an error
        click_on("Déposer le dossier")
        expect(page).to have_content("En attente de réponse...")

        # reload page, if API response was not fetched, it's an error
        visit dossier_path(Dossier.last)
        expect(page).to have_content("En attente de réponse...")

        # and the page starts polling
        expect(page).to have_content("Recherche en cours.")

        # failed search
        VCR.use_cassette('referentiel/kthxbye_as_user') do
          fill_in("Numero de bâtiment", with: "kthxbye")
          fill_in("un autre champ", with: "focus out for autosave")

          perform_enqueued_jobs do
            # then the API response is fetched and tada... another error : bad data -> error
            expect(page).to have_content("Résultat introuvable. Vérifiez vos informations.")
          end
        end

        # success search
        VCR.use_cassette('referentiel/rnb_as_user') do
          fill_in("Numero de bâtiment", with: "PG46YY6YWCX8")
          perform_enqueued_jobs do
            expect(page).to have_content("Référence trouvée : PG46YY6YWCX8")
            dossier = Dossier.last

            # check prefill values in db
            expect(dossier.public_flat_champs.find { it.stable_id.to_s == referentiel_stable_id.to_s }.value).to eq("PG46YY6YWCX8")
            expect(dossier.public_flat_champs.find { it.stable_id.to_s == prefill_text_stable_id.to_s }.value).to eq("constructed")
            expect(dossier.public_flat_champs.find { it.stable_id.to_s == prefill_boolean_stable_id.to_s }.value).to eq("true")
            repetition_values = dossier.public_flat_champs.filter { it.stable_id.to_s == prefill_repetition_children_stable_id.to_s }.map(&:value)
            expect(repetition_values).to include("rue du puits")
            expect(repetition_values).to include("place de la bourse")

            # check webpage was also updated
            expect(page).to have_content("Donnée remplie automatiquement.", count: 4)

            # check display_usager populated web page too
            page.find("button.fr-accordion__btn").click
            within(".fr-fieldset__element .fr-collapse") do
              # now we check that the filled libelle for the mapping and the value are in the webpage, with the accordion
              expect(page).to have_content("Coordonées du point : -0.570505392116188, 44.841034137099996")
              expect(page).to have_content("Type de point : Point")
            end

            # check we can create a dossier
            click_on("Déposer le dossier")
            wait_until { procedure.dossiers.en_construction.count == 1 }

            created_dossier = Dossier.last
            # check data is also visible on demande page as an usager
            visit demande_dossier_path(created_dossier)
            expect(page).to have_content("Coordonées du point -0.570505392116188, 44.841034137099996")
            expect(page).to have_content("Type de point Point")
            expect(page).not_to have_content("$.shape.type") # not displayed to usager

            # check data is also visible on demande page as an usager
            visit instructeur_dossier_path(procedure, created_dossier)
            expect(page).to have_content("Sections du formulaire")
            expect(page).not_to have_content("Coordonées du point")
            expect(page).to have_content("Type de point")
            expect(page).to have_content("$.shape.type")
          end
        end
      end
    end

    context 'when referentiel is autocomplete and prefill public_type_de_champs' do
      let(:public_type_de_champs) do
        [
          { type: :referentiel, libelle: 'Numéro FINESS', stable_id: referentiel_stable_id },
          { type: :text, libelle: 'prefill with $.finess', stable_id: prefill_text_stable_id },
          { type: :date, libelle: 'prefill with $.date_extract_finess', stable_id: prefill_date_stable_id },
        ]
      end
      let(:prefill_date_stable_id) { 84 }

      scenario 'Setup as admin, fill in as user, view it as instructeur', js: true, vcr: true do
        visit champs_admin_procedure_path(procedure)
        configure_referentiel('Numéro FINESS')

        # configure connection
        VCR.use_cassette('referentiel/datagouv-finess') do # referentiel is called at autocomplete setup
          fill_in_tiptap_url('https://tabular-api.data.gouv.fr/api/resources/796dfff7-cf54-493a-a0a7-ba3c2024c6f3/data/?finess__contains=')
          insert_tiptap_tag("Valeur saisie par l’usager")
          wait_for_tiptap_test_data_fields
          find("input[name='referentiel[test_data_tiptap][{query}]']").fill_in(with: "010002699")
          find('label[for="referentiel_mode_autocomplete"]').click
          fill_in("Indications à fournir à l’usager concernant le format de saisie attendu", with: "Saisir votre finess")
          click_on('Étape suivante')
          wait_until { Referentiel.count == 1 }
          expect(page).to have_content("Configuration de l’autocomplétion ")
        end

        VCR.use_cassette('referentiel/datagouv-finess') do # referentiel is called at mapping setup
          # configure datasource
          expect(page).not_to have_content("Propriétés qui seront affichées dans les autosuggestions")
          find("input[type=radio][name='referentiel[datasource]']").click
          expect(page).to have_content("Propriétés qui seront affichées dans les autosuggestions")

          # build tiptap template for autocomplete suggestion as `${$.finess} (${$.ej_rs})`
          page.find('button[title="$.finess (010002699)"]').click
          page.find('button[title="$.ej_rs (CENTRE MEDICAL REGINA)"]').click

          click_on('Étape suivante')
          expect(page).to have_content("Pré remplissage des champs et/ou affichage des données récupérées")
        end

        # ensure tiptap template
        referentiel = Referentiel.last
        expect(referentiel.datasource).to eq("$.data")

        # referentiel.json_template['content'][0]['content']
        tiptap_template = referentiel.json_template['content'][0]['content']
        expect(tiptap_template.filter { it['type'] == "mention" }.map { it["attrs"]["id"] }).to match_array(%w[$.finess $.ej_rs])

        #
        # map prefilled champs
        #
        custom_check("data-0-finess")
        custom_check('data-0-date_extract_finess')

        click_on('Étape suivante')
        expect(page).to have_content("Pré remplissage des champs et/ou affichage des données récupérées")

        # choose display usager/instructeur
        custom_check('data-0-adresse_nom_voie-display_usager')
        custom_check('data-0-adresse_nom_voie-display_instructeur')
        click_on("Valider")

        publish(procedure)
        commencer(procedure)

        # fill in autocomplete and select an option
        VCR.use_cassette('referentiel/datagouv-finess-partial-search') do
          referentiel_input = find("##{find(:label, text: 'Numéro FINESS')['for']}")
          referentiel_input.send_keys("01000269")

          # search and click on combobox
          expect(page).to have_content("010002699 CENTRE MEDICAL REGINA")
          find('.fr-ds-combobox__menu .fr-menu__list .fr-menu__item', text: "010002699 CENTRE MEDICAL REGINA").click

          expect(referentiel_input.value.strip).to match("010002699 CENTRE MEDICAL REGINA")

          dossier = Dossier.last

          # wait until selected key had been submitted to backend
          wait_until { dossier.reload.champs.find(&:referentiel).value&.match?(/010002699 CENTRE MEDICAL REGINA/) }

          # wait until refreshed with prefilled values
          expect(page).to have_content("Donnée remplie automatiquement.", count: 2)

          dossier.reload

          expect(dossier.champs.find { _1.stable_id.to_s == prefill_text_stable_id.to_s }.value).to eq("010002699")
          expect(dossier.champs.find { _1.stable_id.to_s == prefill_date_stable_id.to_s }.value).to eq("2004-12-31")

          expect(page).to have_content("$.data[0].adresse_nom_voie")
          expect(page).to have_content("GEORGES GIRERD")

          click_on("Déposer le dossier")
          wait_until { procedure.dossiers.en_construction.count == 1 }

          created_dossier = Dossier.last

          ## check as instructeur
          visit instructeur_dossier_path(procedure, created_dossier)
          expect(page).to have_content("$.data[0].adresse_nom_voie")
          expect(page).to have_content("GEORGES GIRERD")
        end
      end
    end

    context "when referentiel is exact match and prefill types_de_private" do
      let(:public_referentiel_stable_id) { 2 }
      let(:private_referentiel_stable_id) { 4 }
      let(:public_type_de_champs) do
        [
          {
            type: :referentiel,
            libelle: 'Numero de bâtiment public',
            stable_id: public_referentiel_stable_id,
            referentiel: create(:api_referentiel, :exact_match, :with_exact_match_response),
          },
        ]
      end
      let(:private_type_de_champs) do
        [
          { type: :text, libelle: 'prefilled by referentiel.public (with $.statut)', stable_id: prefill_by_public_referentiel_stable_id },
        ]
      end
      let(:prefill_by_public_referentiel_stable_id) { 8 }

      scenario 'prefill annotation : Setup as admin, fill in as user, view it as instructeur', js: true, vcr: true do
        visit champs_admin_procedure_path(procedure)
        configure_referentiel('Numero de bâtiment public')

        # configure connection
        VCR.use_cassette('referentiel/rnb_as_admin') do
          click_on('Étape suivante')
          expect(page).to have_content("Pré remplissage des champs et/ou affichage des données récupérées")
        end

        custom_check("status")
        ## fill a custom libelle to display to instructeur
        fill_in("type_de_champ_referentiel_mapping__.point.coordinates_libelle", with: "Coordonées du point")

        # submit and check values
        click_on('Étape suivante')
        expect(page).to have_content("La configuration du mapping a bien été enregistrée")
        referentiel_tdc = Referentiel.first.type_de_champs.first
        expect(referentiel_tdc.referentiel_mapping.dig("$.status", "prefill")).to eq("1")
        expect(page).to have_content("$.status")

        # prefill an annotation
        page.find("select[name='type_de_champ[referentiel_mapping][$.status][prefill_stable_id]']")
          .select('prefilled by referentiel.public (with $.statut)')
        ##
        # choose display_usager display_instructeur
        ###
        # choose string value for instructeur
        custom_check('point-type-display_instructeur')
        click_on("Valider")

        publish(procedure)
        commencer(procedure)

        dossier = Dossier.last
        # success search
        VCR.use_cassette('referentiel/rnb_as_user') do
          fill_in("Numero de bâtiment", with: "PG46YY6YWCX8")
          perform_enqueued_jobs do
            expect(page).to have_content("Référence trouvée : PG46YY6YWCX8")
            dossier.reload
            # check prefill values in db
            expect(dossier.private_flat_champs.find { it.stable_id.to_s == prefill_by_public_referentiel_stable_id.to_s }.value).to eq("constructed")
          end
          click_on("Déposer le dossier")
        end
      end
    end

    context 'when referentiel is exact match and prefills civilite and address champs' do
      let(:prefill_civilite_stable_id) { 336 }
      let(:prefill_address_stable_id) { 672 }

      let(:custom_referentiel_response) do
        {
          "rnb_id" => "TEST123",
          "civilite" => "Monsieur",
          "adresse" => "20 avenue de Ségur, 75007 Paris",
          "is_active" => true,
        }
      end

      let(:ban_api_response) do
        {
          type: "FeatureCollection",
          features: [
            {
              type: "Feature",
                        geometry: { type: "Point", coordinates: [2.3088, 48.8534] },
                        properties: {
                          label: "20 Avenue de Ségur 75007 Paris",
                          type: "housenumber",
                          name: "20 Avenue de Ségur",
                          postcode: "75007",
                          citycode: "75107",
                          city: "Paris",
                          context: "75, Paris, Île-de-France",
                          housenumber: "20",
                          street: "Avenue de Ségur",
                        },
            },
          ],
        }
      end

      let(:public_type_de_champs) do
        [
          {
            type: :referentiel,
            libelle: 'Numero de bâtiment',
            stable_id: referentiel_stable_id,
            referentiel: create(:api_referentiel, :exact_match, last_response: { status: 200, body: custom_referentiel_response }),
          },
          { type: :textarea, libelle: 'un autre champ' },
          { type: :civilite, libelle: 'Civilité préfillée', stable_id: prefill_civilite_stable_id },
          { type: :address, libelle: 'Adresse préfillée', stable_id: prefill_address_stable_id },
        ]
      end

      before do
        stub_request(:get, /rnb-api\.beta\.gouv\.fr/)
          .to_return(status: 200, body: custom_referentiel_response.to_json, headers: { 'Content-Type' => 'application/json' })

        stub_request(:get, /#{Regexp.escape(API_ADRESSE_URL)}/)
          .to_return(status: 200, body: ban_api_response.to_json, headers: { 'Content-Type' => 'application/json' })
      end

      scenario 'civilite and address are prefilled from referentiel data', js: true do
        visit champs_admin_procedure_path(procedure)
        configure_referentiel('Numero de bâtiment')

        # admin: URL already configured by factory, fetch test data and go to mapping
        click_on('Étape suivante')
        expect(page).to have_content("Pré remplissage des champs et/ou affichage des données récupérées")

        # check civilite and address fields for prefill
        custom_check("civilite")
        custom_check("adresse")

        click_on('Étape suivante')
        expect(page).to have_content("La configuration du mapping a bien été enregistrée")

        # select target champs for prefill
        expect(page).to have_content("$.civilite")
        page.find("select[name='type_de_champ[referentiel_mapping][$.civilite][prefill_stable_id]']")
          .select('Civilité préfillée')

        expect(page).to have_content("$.adresse")
        page.find("select[name='type_de_champ[referentiel_mapping][$.adresse][prefill_stable_id]']")
          .select('Adresse préfillée')

        click_on("Valider")

        referentiel_tdc = Referentiel.first.type_de_champs.first
        wait_until { referentiel_tdc.reload.referentiel_mapping.dig("$.civilite", "prefill_stable_id").present? }
        expect(referentiel_tdc.referentiel_mapping.dig("$.civilite", "prefill_stable_id").to_s).to eq(prefill_civilite_stable_id.to_s)
        expect(referentiel_tdc.referentiel_mapping.dig("$.adresse", "prefill_stable_id").to_s).to eq(prefill_address_stable_id.to_s)

        publish(procedure)
        commencer(procedure)

        # user fills in referentiel
        fill_in("Numero de bâtiment", with: "TEST123")
        fill_in("un autre champ", with: "focus out for autosave")

        perform_enqueued_jobs do
          expect(page).to have_content("Référence trouvée : TEST123")

          dossier = Dossier.last
          dossier.reload

          # check civilite was prefilled with normalized value
          civilite_champ = dossier.public_flat_champs.find { it.stable_id.to_s == prefill_civilite_stable_id.to_s }
          expect(civilite_champ.value).to eq("M.")

          # check address was prefilled and resolved via BAN API
          address_champ = dossier.public_flat_champs.find { it.stable_id.to_s == prefill_address_stable_id.to_s }
          expect(address_champ.external_id).to eq("20 avenue de Ségur, 75007 Paris")
          expect(address_champ.value).to be_present
          expect(address_champ.value_json).to be_present

          # check UI shows prefilled badges
          expect(page).to have_content("Donnée remplie automatiquement.", count: 2)

          # the polling stream re-renders the address fieldset: the combobox
          # must pick the resolved address up from its new props
          expect(page).to have_field(address_champ.focusable_input_id, with: "20 Avenue de Ségur 75007 Paris")

          # check we can create a dossier
          click_on("Déposer le dossier")
          wait_until { procedure.dossiers.en_construction.count == 1 }
        end
      end
    end
  end

  context 'when instructeur fill in private_type_de_champs' do
    context 'when referentiel is exact match' do
      let(:private_referentiel_stable_id) { 4 }
      let(:prefill_by_private_referentiel_stable_id) { 8 }
      let(:private_type_de_champs) do
        [
          {
            libelle: 'repetition',
            type: :repetition,
            mandatory: true,
            children: [
              {
                type: :referentiel,
                referentiel_id: create(:api_referentiel, :exact_match, :with_exact_match_response).id,
                libelle: 'Numero de bâtiment private inside repetition',
                stable_id: private_referentiel_stable_id,
              },
              {
                type: :text,
                libelle: '$.statut',
                stable_id: prefill_by_private_referentiel_stable_id,
              },
            ],
          },
        ]
      end

      scenario 'Setup as admin, fill in annotations', js: true, vcr: true do
        visit annotations_admin_procedure_path(procedure)
        configure_referentiel('Numero de bâtiment private inside repetition')

        # configure connection
        VCR.use_cassette('referentiel/rnb_as_admin') do
          click_on('Étape suivante')
          expect(page).to have_content("Pré remplissage des champs et/ou affichage des données récupérées")
        end

        ##
        # choose prefill stable ids
        ###
        expect(page).to have_content("$.status")
        custom_check("status")
        click_on('Étape suivante')

        # bind it to the expected champs
        expect(page).to have_content("La configuration du mapping a bien été enregistrée")

        # prefill an annotation
        page.find("select[name='type_de_champ[referentiel_mapping][$.status][prefill_stable_id]']")
          .select('repetition - $.statut')

        click_on("Valider")

        publish(procedure)

        dossier = create(:dossier, :en_construction, procedure:)

        visit annotations_privees_instructeur_dossier_path(dossier.procedure, dossier)

        expect(page).to have_content("en construction")
        VCR.use_cassette('referentiel/rnb_as_user') do
          fill_in("Numero de bâtiment private inside repetition", with: "PG46YY6YWCX8")
          perform_enqueued_jobs do
            expect(page).to have_content("Référence trouvée : PG46YY6YWCX8")
            dossier.reload
            # check prefill values in db
            expect(dossier.private_flat_champs.find { it.stable_id.to_s == prefill_by_private_referentiel_stable_id.to_s }.value).to eq("constructed")
          end
        end
      end
    end

    context 'when referentiel is autocomplete' do
      let(:private_type_de_champs) do
        [
          {
            type: :repetition,
            libelle: 'repetition',
            mandatory: true,
            children: [
              { type: :referentiel, libelle: 'Numéro FINESS' },
              { type: :text, libelle: 'prefill with $.finess' },
              { type: :date, libelle: 'prefill with $.date_extract_finess' },
            ],
          },
        ]
      end

      scenario "Setup as admin, fill in annotations as instructeur", js: true, vcr: true do
        visit annotations_admin_procedure_path(procedure)
        configure_referentiel('Numéro FINESS')

        # configure connection
        VCR.use_cassette('referentiel/datagouv-finess') do # referentiel is called at autocomplete setup
          fill_in_tiptap_url('https://tabular-api.data.gouv.fr/api/resources/796dfff7-cf54-493a-a0a7-ba3c2024c6f3/data/?finess__contains=')
          insert_tiptap_tag("Valeur saisie par l’usager")
          wait_for_tiptap_test_data_fields
          find("input[name='referentiel[test_data_tiptap][{query}]']").fill_in(with: "010002699")
          find('label[for="referentiel_mode_autocomplete"]').click
          fill_in("Indications à fournir à l’usager concernant le format de saisie attendu", with: "Saisir votre finess")
          click_on('Étape suivante')
          wait_until { Referentiel.count == 1 }
          expect(page).to have_content("Configuration de l’autocomplétion ")
        end

        # configuration autocomplete
        VCR.use_cassette('referentiel/datagouv-finess') do # referentiel is called at mapping setup
          # configure datasource
          expect(page).not_to have_content("Propriétés qui seront affichées dans les autosuggestions")
          find("input[type=radio][name='referentiel[datasource]']").click
          expect(page).to have_content("Propriétés qui seront affichées dans les autosuggestions")

          # build tiptap template for autocomplete suggestion as `${$.finess} (${$.ej_rs})`
          page.find('button[title="$.finess (010002699)"]').click
          page.find('button[title="$.ej_rs (CENTRE MEDICAL REGINA)"]').click

          click_on('Étape suivante')
          expect(page).to have_content("Pré remplissage des champs et/ou affichage des données récupérées")
        end

        #
        # map prefilled champs
        #
        custom_check("data-0-finess")
        custom_check('data-0-date_extract_finess')

        click_on('Étape suivante')
        click_on("Valider")

        publish(procedure)

        # fill in autocomplete and select an option
        dossier = create(:dossier, :en_construction, procedure:)

        visit annotations_privees_instructeur_dossier_path(dossier.procedure, dossier)

        VCR.use_cassette('referentiel/datagouv-finess-partial-search') do
          referentiel_input = find("##{find(:label, text: 'Numéro FINESS')['for']}")
          referentiel_input.send_keys("01000269")

          # search and click on combobox
          expect(page).to have_content("010002699 CENTRE MEDICAL REGINA")
          find('.fr-ds-combobox__menu .fr-menu__list .fr-menu__item', text: "010002699 CENTRE MEDICAL REGINA").click

          expect(referentiel_input.value.strip).to match("010002699 CENTRE MEDICAL REGINA")

          dossier = Dossier.last

          # wait until selected key had been submitted to backend
          wait_until { dossier.reload.private_flat_champs.find(&:repetition?).rows.first.flat_children.find(&:referentiel?).value&.match?(/010002699 CENTRE MEDICAL REGINA/) }

          # wait until refreshed with prefilled values
          expect(page).to have_content("Donnée remplie automatiquement.", count: 2)
          expect(dossier.reload.private_flat_champs.find(&:repetition?).rows.first.flat_children.map(&:value)).to include("010002699")
        end
      end
    end
  end

  context 'when the instructeur homologates a dossier to unlock the rest of the usager form' do
    include Logic

    let(:repetition_stable_id) { 310 }
    let(:dirigeant_nom_stable_id) { 311 }
    let(:homologation_stable_id) { 320 }
    let(:referentiel) { create(:api_referentiel, :exact_match) }

    # La condition sur l'annotation est posée en factory : `annotation_condition_champs_public`
    # reste éteint, ce qui prouve au passage que le runtime ne le lit jamais.
    let(:public_type_de_champs) do
      [
        {
          type: :repetition,
          libelle: 'Dirigeants',
          stable_id: repetition_stable_id,
          # Sans quoi le dossier naît avec une ligne vide (build_default_champs_for),
          # alors que le bloc est fermé au dépôt : c'est l'API qui crée les lignes.
          mandatory: false,
          condition: ds_eq(champ_value(homologation_stable_id), constant(true)),
          children: [{ type: :text, libelle: 'Nom du dirigeant', stable_id: dirigeant_nom_stable_id }],
        },
      ]
    end

    let(:private_type_de_champs) do
      [
        { type: :checkbox, libelle: 'Homologation', stable_id: homologation_stable_id },
        {
          type: :referentiel,
          libelle: 'Validation SIAF',
          referentiel:,
          referentiel_mapping: {
            "$.dirigeant[0].nom" => { prefill: "1", prefill_stable_id: dirigeant_nom_stable_id, type: "string" },
          },
        },
      ]
    end

    let(:dossier) { create(:dossier, :en_instruction, procedure:) }

    def public_champs_with(stable_id)
      dossier.reload.public_flat_champs.filter { it.stable_id == stable_id }
    end

    # Pas de `vcr: true` : sans fixture par exemple, VCR passerait en enregistrement
    # et rouvrirait le réseau réel. Les cassettes imbriquées suffisent.
    scenario 'the instructeur homologates, reviews the proposal, then sends it', js: true do
      expect(public_champs_with(repetition_stable_id).first).not_to be_visible

      visit annotations_privees_instructeur_dossier_path(procedure, dossier)
      custom_check(find(:label, text: 'Homologation')['for'])
      expect(page).to have_content('Annotations enregistrées')

      wait_until { public_champs_with(repetition_stable_id).first.visible? }

      VCR.use_cassette('referentiel/siaf_homologation') do
        fill_in('Validation SIAF', with: 'JE-VALIDE')
        perform_enqueued_jobs do
          expect(page).to have_content('Référence trouvée : JE-VALIDE')
        end
      end

      # La proposition attend sur le buffer : le dossier de l'usager n'a pas bougé.
      expect(page).to have_content('le dossier de l’usager est prêt à être prérempli')
      expect(page).to have_text('Ajout de l’élément « Dirigeants 2 »')
      expect(public_champs_with(dirigeant_nom_stable_id).map(&:value)).to eq([])

      commentaires_count = dossier.commentaires.count
      click_on 'Préremplir le dossier et informer l’usager qu’il peut compléter son dossier'
      expect(page).to have_content('Le dossier a été prérempli et l’usager a été informé')

      expect(public_champs_with(dirigeant_nom_stable_id).map(&:value)).to match_array(['Dupont', 'Martin'])
      # Une demande de complément, et pas en plus le message générique de modification.
      expect(dossier.commentaires.count).to eq(commentaires_count + 1)
      expect(dossier).to be_en_construction
      expect(dossier.pending_correction).to be_dossier_complement

      login_as dossier.user, scope: :user
      visit modifier_dossier_path(dossier)

      expect(page).to have_content('Dirigeants')
      expect(page).to have_field('Nom du dirigeant', with: 'Dupont')
      expect(page).to have_field('Nom du dirigeant', with: 'Martin')
    end
  end

  private

  def publish(procedure)
    # now procedure should be publishable
    visit admin_procedure_path(procedure)
    expect(page).to have_content("Publier")
    click_on("Publier")

    # publish
    fill_in("procedure[path]", with: "htxbye")
    fill_in("procedure[lien_site_web]", with: "google.fr")
    within("form[action='#{admin_procedure_publish_path(procedure)}']") do
      click_on("publish")
    end
    wait_until { procedure.reload.published_revision.present? }
  end

  def commencer(procedure)
    # start a dossier
    visit commencer_path(procedure.path)
    click_on("Commencer un dossier")
    find('label', text: "Pour vous").click
    expect(page).to have_content("Votre identité")
    fill_in("Prénom", with: "Jeanne")
    fill_in("Nom", with: "Dupont")
    within "#identite-form" do
      click_on 'Continuer'
    end
    expect(page).to have_content("Identité enregistrée")
  end

  def tiptap_editor
    find('.tiptap-editor')
  end

  def fill_in_tiptap_url(url)
    editor = tiptap_editor
    editor.click
    editor.send_keys([:control, 'a'], :backspace) # clear
    editor.send_keys(url)
  end

  def insert_tiptap_tag(label, insert_after: '')
    if insert_after.present?
      page.execute_script(
        "document.querySelector('[data-controller*=\"tiptap\"]').dataset.tiptapInsertAfterTagValue = arguments[0]",
        insert_after
      )
    end
    find('.fr-tags-group button', text: label).click
    if insert_after.present?
      page.execute_script(
        "document.querySelector('[data-controller*=\"tiptap\"]').dataset.tiptapInsertAfterTagValue = ''"
      )
    end
  end

  def wait_for_tiptap_test_data_fields
    expect(page).to have_css('#test-data-fields table')
  end
end
