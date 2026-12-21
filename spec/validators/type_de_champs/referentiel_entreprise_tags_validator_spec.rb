# frozen_string_literal: true

RSpec.describe TypeDeChamps::ReferentielEntrepriseTagsValidator do
  subject { procedure.validate(:public_type_de_champs_editor) }

  let(:procedure) { create(:procedure, for_individual:, public_type_de_champs: [{ type: :referentiel, stable_id: 200 }]) }
  let(:url_tiptap) do
    {
      "type" => "doc",
      "content" => [
        {
          "type" => "paragraph",
          "content" => [
            { "type" => "text", "text" => "https://api.gouv.fr/" },
            { "type" => "mention", "attrs" => { "id" => tag, "label" => "Tag" } },
          ],
        },
      ],
    }
  end
  let(:errors) { procedure.errors.details[:public_draft_type_de_champs] }

  before do
    ref_tdc = procedure.draft_revision.type_de_champs.find { it.stable_id == 200 }
    ref_tdc.update!(referentiel: create(:api_referentiel, :exact_match, url_tiptap:, test_data_tiptap: { tag => "44011762001530" }))
    subject
  end

  context 'on a procedure for individuals, with the demandeur SIRET tag' do
    let(:for_individual) { true }
    let(:tag) { ReferentielService::DEMANDEUR_SIRET_TAG }

    it { expect(errors).to include(hash_including(error: :referentiel_entreprise_tag_for_individual)) }
  end

  context 'on a procedure for individuals, with the demandeur SIREN tag' do
    let(:for_individual) { true }
    let(:tag) { ReferentielService::DEMANDEUR_SIREN_TAG }

    it { expect(errors).to include(hash_including(error: :referentiel_entreprise_tag_for_individual)) }
  end

  context 'on a procedure for individuals, with the usager input only' do
    let(:for_individual) { true }
    let(:tag) { ReferentielService::USAGER_INPUT_TAG }

    it { expect(errors).not_to include(hash_including(error: :referentiel_entreprise_tag_for_individual)) }
  end

  context 'on a procedure for entreprises' do
    let(:for_individual) { false }
    let(:tag) { ReferentielService::DEMANDEUR_SIRET_TAG }

    it { expect(errors).not_to include(hash_including(error: :referentiel_entreprise_tag_for_individual)) }
  end
end
