# frozen_string_literal: true

describe FinalizeChampSuggestionsJob do
  it 'finalizes the suggestions' do
    dossier = dossiers.en_construction
    expect(dossier).to receive(:finalize_champ_suggestions!)

    described_class.perform_now(dossier)
  end
end
