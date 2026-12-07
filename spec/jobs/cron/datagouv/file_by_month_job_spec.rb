# frozen_string_literal: true

RSpec.describe Cron::Datagouv::FileByMonthJob, type: :job do
  describe 'data_for' do
    let(:month) { Date.parse('01/01/2024') }

    subject { Cron::Datagouv::FileByMonthJob.new.send(:data_for, month:) }

    context 'when a dossier has been created and submitted during the target month' do
      let!(:dossier) { create(:dossier, created_at: Date.parse('10/01/2024'), depose_at: Date.parse('15/01/2024')) }

      it { is_expected.to eq(['2024-01', 1, 1]) }
    end

    context 'when a dossier has been created before the target month and submitted during it' do
      let!(:dossier) { create(:dossier, created_at: Date.parse('15/12/2023'), depose_at: Date.parse('15/01/2024')) }

      it { is_expected.to eq(['2024-01', 0, 1]) }
    end

    context 'when a dossier has been created during the target month but not submitted' do
      let!(:dossier) { create(:dossier, created_at: Date.parse('15/01/2024')) }

      it { is_expected.to eq(['2024-01', 1, 0]) }
    end

    context 'when dossiers were deleted' do
      let!(:deleted_dossier) { create(:deleted_dossier, created_at: Date.parse('10/01/2024'), depose_at: Date.parse('15/01/2024')) }

      it { is_expected.to eq(['2024-01', 1, 1]) }
    end
  end
end
