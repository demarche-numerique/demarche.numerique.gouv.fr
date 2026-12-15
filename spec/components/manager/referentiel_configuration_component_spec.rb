# frozen_string_literal: true

RSpec.describe Manager::ReferentielConfigurationComponent, type: :component do
  let(:base_stable_id) { ActiveRecord::Base.connection.select_value("SELECT last_value FROM types_de_champ_id_seq").to_i }
  let(:nom_stable_id) { base_stable_id + 101 }
  let(:prenom_stable_id) { base_stable_id + 102 }
  let(:referentiel_stable_id) { base_stable_id + 103 }
  let(:finess_stable_id) { base_stable_id + 104 }
  let(:referentiel) { create(:api_referentiel, :exact_match) }
  let(:referentiel_mapping) { {} }
  let(:referentiel_type_de_champ) { { type: :referentiel, libelle: 'Bâtiment', stable_id: referentiel_stable_id, referentiel:, referentiel_mapping: } }
  let(:public_type_de_champs) do
    [
      { type: :text, libelle: 'Nom', stable_id: nom_stable_id },
      { type: :repetition, libelle: 'Dirigeants', children: [{ type: :text, libelle: 'Prénom', stable_id: prenom_stable_id }] },
      referentiel_type_de_champ,
    ]
  end
  let(:private_type_de_champs) { [] }
  let(:procedure) { create(:procedure, :published, public_type_de_champs:, private_type_de_champs:) }
  let(:revision) { procedure.published_revision }

  subject(:page) do
    render_inline(described_class.new(procedure:, revision:, type_de_champ: revision.type_de_champ(referentiel_stable_id)))
  end

  def usages = page.css('tbody tr td:last-child').map { it.text.squish }

  context 'when no data of the response is used' do
    let(:referentiel_mapping) { { "$.id" => { type: "integer_number", example_value: "42" } } }

    it 'says so, and shows the URLs the field calls' do
      expect(page).to have_text("Aucune donnée de la réponse n’est pré-remplie ni affichée.")
      expect(page).to have_text("https://rnb-api.beta.gouv.fr/api/alpha/buildings/{Valeur saisie par l'usager}/")
      expect(page).to have_text("https://rnb-api.beta.gouv.fr/api/alpha/buildings/PG46YY6YWCX8/")
      expect(usages).to eq(["—"])
    end
  end

  context 'when the response prefills and displays fields' do
    let(:private_type_de_champs) { [{ type: :text, libelle: 'FINESS', stable_id: finess_stable_id }] }
    let(:referentiel_mapping) do
      {
        "$.nom" => { prefill: "1", prefill_stable_id: nom_stable_id.to_s },
        "$.finess" => { prefill: "1", prefill_stable_id: finess_stable_id.to_s },
        "$.dirigeants[0].prenom" => { prefill: "1", prefill_stable_id: prenom_stable_id.to_s, display_usager: "1" },
        "$.ville" => { prefill: "1", prefill_stable_id: (base_stable_id + 999).to_s },
        "$.ok" => { prefill: "1" },
        "$.statut" => { type: "string", libelle: "Statut", display_usager: "1", display_instructeur: "1" },
        "$.id" => { type: "integer_number" },
      }
    end

    it 'tells what each piece of data is used for, the unused ones last' do
      expect(usages[0..3]).to match_array([
        "Pré-remplit « Nom » (n° #{nom_stable_id})",
        "Pré-remplit l’annotation « FINESS » (n° #{finess_stable_id}), seulement tant que le dossier est en brouillon",
        "Pré-remplit « Prénom » (n° #{prenom_stable_id}), dans le bloc répétable « Dirigeants » ; l’affichage coché est ignoré",
        "Affichée à l’usager et à l’instructeur sous « Statut »",
      ])
      expect(page.css('details tbody tr td:last-child').map { it.text.squish }).to match_array([
        "Pré-remplit le champ n° #{base_stable_id + 999}, absent de cette version : ignoré",
        "Pré-remplissage coché sans champ cible : ignoré",
        "—",
      ])
      expect(page).to have_css('details summary', text: '3 données non utilisées')
      expect(page).not_to have_text("Aucune donnée de la réponse")
    end
  end

  context 'when an internal field prefills an applicant field' do
    let(:public_type_de_champs) { [{ type: :text, libelle: 'Nom', stable_id: nom_stable_id }] }
    let(:private_type_de_champs) { [referentiel_type_de_champ] }
    let(:referentiel_mapping) do
      {
        "$.nom" => { prefill: "1", prefill_stable_id: nom_stable_id.to_s },
        "$.statut" => { libelle: "Statut", display_instructeur: "1" },
      }
    end

    it 'proposes the value, and displays data on the printed application only' do
      expect(usages).to match_array([
        "Propose une valeur pour le champ public « Nom » (n° #{nom_stable_id}), seulement quand le dossier est en construction ou peut y repasser",
        "Affichée sous « Statut » à l’impression du dossier seulement",
      ])
    end
  end

  context 'when every prefill is ignored' do
    let(:referentiel_mapping) { { "$.ok" => { prefill: "1" } } }

    it 'says no data is used, and lists the ignored data in the main table' do
      expect(page).to have_text("Aucune donnée de la réponse n’est pré-remplie ni affichée.")
      expect(usages).to eq(["Pré-remplissage coché sans champ cible : ignoré"])
      expect(page).not_to have_css('details')
    end
  end

  context 'when an exact match keeps an old autocomplete configuration and a stored result path' do
    let(:referentiel) { create(:api_referentiel, :exact_match, datasource: '$.data', json_template: { type: 'doc', content: [] }, result_path: '$.results') }

    it 'shows the result path used at runtime, and no suggestions' do
      expect(page).to have_text('$.results')
      expect(page).not_to have_text('Liste lue en')
    end
  end

  context 'when the field autocompletes' do
    let(:referentiel) { create(:api_referentiel, :autocomplete, datasource: '$.data') }

    it 'shows how the suggestions are read and rendered' do
      expect(page).to have_text("Liste lue en $.data, chaque suggestion affichée comme {$.finess} ({$.ej_rs})")
    end
  end
end
