# frozen_string_literal: true

describe BuildChampSuggestionsJob do
  it 'runs on the critical queue and builds the suggestions' do
    dossier = dossiers.brouillon
    expect(dossier).to receive(:build_champ_suggestions!)

    expect(described_class.new.queue_name).to eq('critical')
    described_class.perform_now(dossier)
  end
end
