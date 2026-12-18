# frozen_string_literal: true

describe EditableChamp::TextareaComponent, type: :component do
  let_it_be(:procedure) { create(:procedure, public_type_de_champs: [{ type: :textarea, character_limit: '400' }]) }
  let_it_be(:dossier) { create(:dossier, procedure:) }

  let(:champ) { dossier.champs.first }

  subject(:message) do
    component = nil
    ActionView::Base.empty.form_for(champ, url: '/') do |form|
      component = described_class.new(form:, champ:)
    end

    render_inline(component).css('[role=status]').text.squish
  end

  before { champ.value = value }

  # 6 characters as Word counts them, 11 bytes, 7 with the carriage return
  let(:line) { "L’été\r\n" }

  context 'below 75% of the limit' do
    let(:value) { (line * 49) + 'à' * 5 }

    it { is_expected.to be_empty }
  end

  context 'at 75% of the limit' do
    let(:value) { line * 50 }

    it { is_expected.to eq('Il vous reste 100 caractères.') }
  end

  context 'one character below the limit' do
    let(:value) { (line * 66) + 'à' * 3 }

    it { is_expected.to eq('Il vous reste 1 caractère.') }
  end

  context 'at the limit' do
    let(:value) { (line * 66) + 'à' * 4 }

    it { is_expected.to eq('Vous avez atteint la taille maximale conseillée.') }
  end

  context 'one character above the limit' do
    let(:value) { (line * 66) + 'à' * 5 }

    it { is_expected.to eq('Votre texte dépasse de 1 caractère la taille conseillée (400 caractères).') }
  end

  context 'above the limit' do
    let(:value) { line * 70 }

    it { is_expected.to eq('Votre texte dépasse de 20 caractères la taille conseillée (400 caractères).') }

    it 'is translated in English' do
      I18n.with_locale(:en) do
        expect(message).to eq('Your text is 20 characters over the recommended size (400 characters).')
      end
    end
  end
end
