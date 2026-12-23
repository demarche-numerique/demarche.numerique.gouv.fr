# frozen_string_literal: true

describe AccountSelfDeletionConcern do
  let(:user) { create(:user) }
  let(:user_session) { user.open_user_session!('Firefox') }

  describe '#self_deletion_offered?' do
    it { expect(user.self_deletion_offered?).to be true }

    it 'is not offered to an account with a role' do
      expect(administrateurs.default.user.self_deletion_offered?).to be false
      expect(instructeurs.default.user.self_deletion_offered?).to be false
      expect(experts.default.user.self_deletion_offered?).to be false
      expect(create(:gestionnaire).user.self_deletion_offered?).to be false
    end
  end

  describe '#self_deletion_blocker' do
    subject { user.self_deletion_blocker(user_session) }

    context 'with a draft and a decided dossier' do
      before do
        create(:dossier, user:)
        create(:dossier, :accepte, user:)
      end

      it { is_expected.to be_nil }
    end

    context 'with a submitted dossier' do
      before { create(:dossier, :en_construction, user:) }

      it { is_expected.to eq(:open_dossiers) }
    end

    context 'with a submitted dossier in the trash, deleted with the account' do
      before { create(:dossier, :en_construction, user:, hidden_by_user_at: 1.day.ago) }

      it { is_expected.to be_nil }
    end

    context 'with a submitted dossier of a removed procedure, still in its list' do
      before { create(:dossier, :en_construction, user:, hidden_by_administration_at: 1.day.ago, hidden_by_reason: :procedure_removed) }

      it { is_expected.to eq(:open_dossiers) }
    end

    context 'with a dossier under review' do
      before { create(:dossier, :en_instruction, user:) }

      it { is_expected.to eq(:open_dossiers) }
    end

    context 'with a dossier under review, trashed as it was taken up' do
      before { create(:dossier, :en_instruction, user:, hidden_by_user_at: 1.day.ago) }

      it { is_expected.to eq(:open_dossiers) }
    end

    context 'with a transfer of its dossiers waiting to be accepted' do
      before { create(:dossier_transfer, dossiers: [create(:dossier, :accepte, user:)]) }

      it { is_expected.to eq(:pending_transfer) }
    end

    context 'with a transfer of dossiers in the trash only, which nobody can accept' do
      before { create(:dossier_transfer, dossiers: [create(:dossier, :accepte, user:, hidden_by_user_at: 1.day.ago)]) }

      it { is_expected.to be_nil }
    end

    context 'with a dossier this session cannot open, its procedure requiring FranceConnect+' do
      before { create(:dossier, :accepte, user:, procedure: create(:procedure, :published, france_connect_plus_required: true)) }

      it { is_expected.to eq(:france_connect_plus) }
    end
  end

  describe '#self_deletion_dossier_counts' do
    it 'counts the submitted dossiers in the trash, not the decided ones the administration no longer keeps' do
      create(:dossier, :en_construction, user:, hidden_by_user_at: 1.day.ago)
      create(:dossier, :en_construction, user:, hidden_by_expired_at: 1.day.ago)
      create(:dossier, :accepte, user:, hidden_by_administration_at: 1.day.ago)
      create(:dossier, :refuse, user:, hidden_by_expired_at: 1.day.ago)

      expect(user.self_deletion_dossier_counts).to eq(drafts: 0, trashed: 2, decided: 0)
    end
  end

  describe '#delete_own_account' do
    subject { user.delete_own_account(user_session) }

    let!(:draft) { create(:dossier, user:) }
    let!(:trashed) { create(:dossier, :en_construction, :hidden_by_user, user:) }
    let!(:decided) { create(:dossier, :accepte, user:) }

    it 'deletes the account, purges the draft and the trash, and detaches the decided dossier' do
      expect(subject).to be true

      expect(User.find_by(id: user.id)).to be_nil
      expect(Dossier.where(id: [draft, trashed])).to be_empty
      expect(decided.reload).to have_attributes(
        user_id: nil,
        deleted_user_email_never_send: user.email,
        hidden_by_reason: 'user_removed'
      )
    end

    it 'mails the address it was verified on' do
      user.update!(email_verified_at: 1.day.ago)

      expect { subject }.to have_enqueued_mail(UserMailer, :account_deleted).with(user.email, drafts: 1, trashed: 1, decided: 1)
    end

    it 'mails nothing to an address never verified' do
      user.update!(email_verified_at: nil)

      expect { subject }.not_to have_enqueued_mail(UserMailer, :account_deleted)
    end

    it 'mails nothing to an unsubscribed address' do
      user.update!(email_verified_at: 1.day.ago, email_unsubscribed: true)

      expect { subject }.not_to have_enqueued_mail(UserMailer, :account_deleted)
    end

    context 'when a dossier was submitted meanwhile' do
      before do
        user.update!(email_verified_at: 1.day.ago)
        draft.update_columns(state: Dossier.states.fetch(:en_construction))
      end

      it 'deletes nothing and mails nothing' do
        expect { subject }.not_to have_enqueued_mail(UserMailer, :account_deleted)
        expect(subject).to be false
        expect(User.find_by(id: user.id)).to be_present
      end
    end

    context 'when the account got a role meanwhile' do
      before { create(:expert, user:) }

      it 'deletes nothing' do
        expect(subject).to be false
        expect(User.find_by(id: user.id)).to be_present
      end
    end
  end
end
