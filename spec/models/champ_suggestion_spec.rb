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

  describe '.purge_for' do
    let!(:as_target) { build_suggestion.tap(&:save!) }
    let!(:as_source) { build_suggestion(dossier: source, source_dossier: target, position: 2).tap(&:save!) }
    let!(:unrelated) { build_suggestion(dossier: source, source_dossier: source, position: 3).tap(&:save!) }

    it 'deletes the rows where the dossier is the target' do
      described_class.purge_for([target.id])
      expect(described_class.where(id: [as_target.id, as_source.id, unrelated.id])).to contain_exactly(unrelated)
    end

    it 'deletes the rows where the dossier is the source' do
      described_class.purge_for([source.id])
      expect(described_class.where(id: [as_target.id, as_source.id, unrelated.id])).to be_empty
    end

    it 'lets the purged brouillon build again for its new owner' do
      target.update_columns(champ_suggestions_built_at: Time.zone.now)
      described_class.purge_for([target.id])
      expect(target.reload.champ_suggestions_built_at).to be_nil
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

  describe 'the types' do
    def value_from(klass, value, source: nil, target: nil)
      payload = klass.payload_from(value, source_type_champ: source, target_type_champ: target)
      payload&.fetch('value')
    end

    it 'discards a blank value, whatever the type' do
      ChampSuggestion::CLASSES_BY_NAMESPACE.each_value do |class_name|
        expect(value_from(class_name.constantize, '  ', source: 'text', target: 'text')).to be_nil
      end
    end

    it 'keeps a text unless a single-line target would lose its line breaks' do
      expect(value_from(ChampSuggestions::TextSuggestion, 'Marlène', target: 'text')).to eq('Marlène')
      expect(value_from(ChampSuggestions::TextSuggestion, "a\nb", target: 'text')).to be_nil
      expect(value_from(ChampSuggestions::TextSuggestion, "a\nb", target: 'formatted')).to be_nil
      expect(value_from(ChampSuggestions::TextSuggestion, "a\nb", target: 'textarea')).to eq("a\nb")
    end

    it 'keeps an email as is' do
      expect(value_from(ChampSuggestions::EmailSuggestion, 'marlene@exemple.fr')).to eq('marlene@exemple.fr')
    end

    it 'formats a phone number as it is displayed' do
      expect(value_from(ChampSuggestions::PhoneSuggestion, '0612345678')).to eq('06 12 34 56 78')
      expect(value_from(ChampSuggestions::PhoneSuggestion, '+33 6 12 34 56 78')).to eq('06 12 34 56 78')
      expect(value_from(ChampSuggestions::PhoneSuggestion, '+44 20 7946 0958')).to eq('+44 20 7946 0958')
      expect(value_from(ChampSuggestions::PhoneSuggestion, '+590 690 12 34 56')).to eq('0690 12 34 56')
    end

    it 'converts a date to the target type, and never invents an hour' do
      datetime = '2025-10-10T08:35:00+02:00'

      expect(value_from(ChampSuggestions::DateSuggestion, '1985-03-12', source: 'date', target: 'date')).to eq('1985-03-12')
      expect(value_from(ChampSuggestions::DateSuggestion, datetime, source: 'datetime', target: 'date')).to eq('2025-10-10')
      expect(value_from(ChampSuggestions::DateSuggestion, datetime, source: 'datetime', target: 'datetime')).to eq(datetime)
      expect(value_from(ChampSuggestions::DateSuggestion, '1985-03-12', source: 'date', target: 'datetime')).to be_nil
      expect(value_from(ChampSuggestions::DateSuggestion, 'not a date', source: 'date', target: 'date')).to be_nil
    end
  end
end
