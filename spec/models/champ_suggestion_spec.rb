# frozen_string_literal: true

describe ChampSuggestion do
  let(:target) { dossiers.brouillon }
  let(:source) { dossiers.en_construction }

  def build_suggestion(**attributes) = build(:champ_suggestion, dossier: target, source_dossier: source, **attributes)

  describe 'associations and validations' do
    subject { build_suggestion }

    it do
      is_expected.to belong_to(:dossier)
      is_expected.to belong_to(:source_dossier).class_name('Dossier')
      is_expected.to validate_inclusion_of(:position).in_range(1..described_class::MAX_PER_CHAMP).allow_nil
    end
  end

  describe 'source dossier deletion' do
    it 'cascades in the database' do
      other_source = create(:dossier, procedure: source.procedure)
      suggestion = build_suggestion(source_dossier: other_source).tap(&:save!)

      ChampData.where(dossier_id: other_source.id).delete_all
      other_source.delete

      expect(described_class.exists?(suggestion.id)).to be(false)
    end
  end
end
