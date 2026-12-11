# frozen_string_literal: true

describe 'date formats' do
  let(:first) { Time.zone.local(2025, 10, 1, 19, 3) }
  let(:second) { Time.zone.local(2025, 10, 2, 19, 3) }

  it 'writes the day without a leading zero and the first of the month as "1er" in the French long formats' do
    expect(I18n.l(first.to_date, format: :long)).to eq('1er octobre 2025')
    expect(I18n.l(first.to_date)).to eq('1er octobre 2025')
    expect(I18n.l(first, format: :long_with_time)).to eq('1er octobre 2025 à 19:03')
    expect(I18n.l(first, format: :long)).to eq('1er octobre 2025 à 19:03')
    expect(I18n.l(first)).to eq('1er octobre 2025 à 19:03')
    expect(I18n.l(first, format: :long_with_time_and_day)).to eq('mercredi 1er octobre 2025 à 19:03')

    expect(I18n.l(second.to_date, format: :long)).to eq('2 octobre 2025')
    expect(I18n.l(second, format: :long_with_time)).to eq('2 octobre 2025 à 19:03')
    expect(I18n.l(second, format: :long_with_time_and_day)).to eq('jeudi 2 octobre 2025 à 19:03')
  end

  it 'keeps the French short formats' do
    expect(I18n.l(first.to_date, format: :short)).to eq('01/10/2025')
    expect(I18n.l(first, format: :short_with_time)).to eq('01/10/2025 19:03')
    expect(I18n.l(first, format: :short)).to eq('01/10/2025 19:03')
    expect(I18n.l(second.to_date, format: :short)).to eq('02/10/2025')
  end

  it 'renders the time short format like short_with_time in English' do
    I18n.with_locale(:en) { expect(I18n.l(first, format: :short)).to eq(I18n.l(first, format: :short_with_time)) }
  end

  it 'capitalizes the French month of the chart format' do
    expect(I18n.l(first.to_date, format: :month_year)).to eq('Octobre 2025')
    I18n.with_locale(:en) { expect(I18n.l(first.to_date, format: :month_year)).to eq('October 2025') }
  end

  it 'keeps the frozen API format' do
    expect(I18n.l(first.to_date, format: :api)).to eq('01 octobre 2025')
    I18n.with_locale(:en) { expect(I18n.l(first.to_date, format: :api)).to eq('01 October 2025') }
    expect(I18n.l(first, format: :api_datetime)).to eq('01 octobre 2025 19:03')
    I18n.with_locale(:en) { expect(I18n.l(first, format: :api_datetime)).to eq('01 October 2025 19:03') }
  end
end
