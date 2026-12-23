# frozen_string_literal: true

describe Procedure, '#champ_suggestion_partner_ids' do
  before_all { seed "cases/champ_suggestions" }

  let(:source) { procedures.suggestions_source }
  let(:target) { procedures.suggestions_target }

  before do
    enable_champ_matching(source, target)
  end

  it 'finds the partner from either side of the pair' do
    expect(target.champ_suggestion_partner_ids).to eq([source.id])
    expect(source.champ_suggestion_partner_ids).to eq([target.id])
  end

  it 'ignores a pair whose champs were never computed' do
    ProcedureUserOverlap.update_all(champs_computed_at: nil)

    expect(target.champ_suggestion_partner_ids).to eq([])
  end

  it 'ignores a partner without the flag' do
    Flipper.disable(:champ_matching, ProcedureFlipperActor.new(source.id))

    expect(target.champ_suggestion_partner_ids).to eq([])
  end
end
