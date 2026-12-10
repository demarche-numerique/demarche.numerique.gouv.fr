# frozen_string_literal: true

RSpec.describe PasswordComplexityComponent, type: :component do
  subject { render_inline(described_class.new(**params)) }

  context 'when the password is empty' do
    let(:params) { {} }

    it 'renders an empty meter, the title and the hint' do
      subject

      expect(page).to have_css('div.password-complexity.fr-mt-2w.fr-mb-1w[aria-hidden="true"]')
      expect(page).not_to have_css('.password-complexity[class*="complexity-"]')
      expect(page).to have_css('#password_hint.fr-alert.fr-alert--sm.fr-alert--info')
      expect(page).to have_css('#password_hint h3.fr-alert__title[aria-live="polite"][aria-atomic="true"]', text: 'Inscrivez un mot de passe.')
      expect(page).to have_css('#password_hint p', text: 'éviter d’utiliser des suites')
    end
  end

  context 'when the password is too short' do
    let(:params) { { length: 4, min_length: 12, score: 3, min_complexity: 2 } }

    it 'halves the score of the meter' do
      subject

      expect(page).to have_css('.password-complexity.complexity-1')
      expect(page).to have_css('h3.fr-alert__title', text: 'Le mot de passe doit faire au moins 12 caractères.')
      expect(page).to have_css('#password_hint.fr-alert--info p')
    end
  end

  context 'when the password is weak' do
    let(:params) { { length: 20, min_length: 12, score: 2, min_complexity: 3 } }

    it 'renders the weak title and the hint' do
      subject

      expect(page).to have_css('.password-complexity.complexity-2')
      expect(page).to have_css('h3.fr-alert__title', text: 'Mot de passe vulnérable.')
      expect(page).to have_css('#password_hint.fr-alert--info p')
    end
  end

  context 'when the password is strong' do
    let(:params) { { length: 20, min_length: 12, score: 4, min_complexity: 3 } }

    it 'renders a success alert without the hint' do
      subject

      expect(page).to have_css('.password-complexity.complexity-4')
      expect(page).to have_css('#password_hint.fr-alert.fr-alert--sm.fr-alert--success')
      expect(page).not_to have_css('#password_hint.fr-alert--info')
      expect(page).to have_css('h3.fr-alert__title', text: 'Mot de passe suffisamment fort et sécurisé.')
      expect(page).not_to have_css('#password_hint p')
    end
  end
end
