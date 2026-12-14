# frozen_string_literal: true

describe 'date formats' do
  let(:time) { Time.zone.local(2026, 12, 1, 14, 5) }

  it 'renders the long and short formats in French' do
    expect(I18n.l(time.to_date, format: :long)).to eq('01 décembre 2026')
    expect(I18n.l(time, format: :long_with_time)).to eq('01 décembre 2026 à 14:05')
    expect(I18n.l(time, format: :long_with_time_and_day)).to eq('mardi 1 décembre 2026 à 14:05')
    expect(I18n.l(time.to_date, format: :short)).to eq('01/12/2026')
    expect(I18n.l(time, format: :short_with_time)).to eq('01/12/2026 14:05')
  end

  it 'renders the rails-i18n long time format as L2' do
    expect(I18n.l(time, format: :long)).to eq(I18n.l(time, format: :long_with_time))
  end
end
