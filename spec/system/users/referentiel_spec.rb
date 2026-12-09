# frozen_string_literal: true

describe 'referentiel champ', js: true do
  let(:user) { users.usager }
  let(:referentiel) { create(:api_referentiel, :autocomplete, datasource: '$.data') }
  let(:procedure) { create(:procedure, :published, :for_individual, public_type_de_champs: [{ type: :referentiel, libelle: 'N° RPPS', referentiel: }]) }
  let(:dossier) { create(:dossier, :with_individual, procedure:, user:) }

  before do
    login_as user, scope: :user
    visit brouillon_dossier_path(dossier)
  end

  scenario "the usager is told when the search fails, instead of seeing an empty list" do
    stub_request(:get, /tabular-api/).to_return(status: 400)

    find('.fr-input-group.address-ban input[role="combobox"]').fill_in(with: '10 003 394 896')

    expect(page).to have_css('.fr-message--error', text: 'La recherche n’a pas abouti. Vérifiez le format de votre saisie ou réessayez plus tard.')
  end
end
