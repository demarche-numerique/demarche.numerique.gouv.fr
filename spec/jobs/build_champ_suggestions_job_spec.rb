# frozen_string_literal: true

describe BuildChampSuggestionsJob do
  it 'builds the suggestions' do
    dossier = dossiers.brouillon
    expect(dossier).to receive(:build_champ_suggestions!)

    described_class.perform_now(dossier)
  end
end
