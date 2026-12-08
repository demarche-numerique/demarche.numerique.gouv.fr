# frozen_string_literal: true

RSpec.describe Cron::Datagouv::FileByMonthJob, type: :job do
  describe 'data_for' do
    let(:month) { Time.zone.local(2030, 1, 1) }

    subject { Cron::Datagouv::FileByMonthJob.new.send(:data_for, month:) }

    def create_dossier_at(date, *traits, **attributes)
      travel_to(Time.zone.parse(date)) { create(:dossier, *traits, **attributes) }
    end

    before { create_dossier_at('15/12/2029') }

    context 'when dossiers have been created during the target month' do
      before do
        create_dossier_at('01/01/2030 00:00')
        create_dossier_at('31/01/2030 23:59')
        create_dossier_at('01/02/2030 00:00')
      end

      it { is_expected.to eq(['2030-01', 2, 0, 0, 0]) }
    end

    context 'when a brouillon created during the target month was deleted without a trace' do
      before do
        create_dossier_at('10/01/2030')
        create_dossier_at('11/01/2030').destroy!
        create_dossier_at('12/01/2030')
      end

      it { is_expected.to eq(['2030-01', 3, 0, 0, 0]) }
    end

    context 'when a preview dossier has been created during the target month' do
      before do
        create_dossier_at('10/01/2030')
        create_dossier_at('11/01/2030', for_procedure_preview: true)
      end

      it { is_expected.to eq(['2030-01', 1, 0, 0, 0]) }
    end

    context 'when a dossier created before the target month has been submitted during it' do
      let!(:dossier) { create(:dossier, depose_at: Date.parse('15/01/2030')) }

      it { expect(subject[2]).to eq(1) }
    end

    context 'when deleted dossiers have been submitted during the target month' do
      let!(:deleted_dossier) { create(:deleted_dossier, depose_at: Date.parse('15/01/2030')) }

      it { expect(subject[2]).to eq(1) }
    end

    context 'when dossiers have been processed during the target month' do
      before do
        create_dossier_at('15/01/2030', :accepte)
        create_dossier_at('20/01/2030', :refuse)
        create_dossier_at('25/01/2030', :accepte, for_procedure_preview: true)
        create_dossier_at('01/02/2030 12:00', :sans_suite)
      end

      it { expect(subject[3]).to eq(2) }
    end

    context 'when processed dossiers have been deleted during the target month' do
      before do
        create(:deleted_dossier, dossier_id: 1, state: :accepte, created_at: Time.zone.parse('10/01/2030'))
        create(:deleted_dossier, dossier_id: 2, state: :sans_suite, created_at: Time.zone.parse('31/01/2030 23:59'))
        create(:deleted_dossier, dossier_id: 3, state: :en_construction, created_at: Time.zone.parse('15/01/2030'))
        create(:deleted_dossier, dossier_id: 4, state: :refuse, created_at: Time.zone.parse('01/02/2030'))
      end

      it { expect(subject.last).to eq(2) }
    end
  end
end
