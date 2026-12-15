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

    context 'with a brouillon and a decided dossier' do
      before do
        create(:dossier, user:)
        create(:dossier, :accepte, user:)
      end

      it { is_expected.to be_nil }
    end

    context 'with a submitted dossier, even in the trash' do
      before { create(:dossier, :en_construction, user:, hidden_by_user_at: 1.day.ago) }

      it { is_expected.to eq(:dossiers_en_cours) }
    end

    context 'with a dossier under review' do
      before { create(:dossier, :en_instruction, user:) }

      it { is_expected.to eq(:dossiers_en_cours) }
    end

    context 'with a dossier this session cannot open, its procedure requiring FranceConnect+' do
      before { create(:dossier, :accepte, user:, procedure: create(:procedure, :published, france_connect_plus_required: true)) }

      it { is_expected.to eq(:france_connect_plus) }
    end
  end

  describe '#delete_own_account' do
    subject { user.delete_own_account(user_session) }

    let!(:brouillon) { create(:dossier, user:) }
    let!(:decided) { create(:dossier, :accepte, user:) }

    it 'deletes the account, purges the brouillon and detaches the decided dossier' do
      expect(subject).to be true

      expect(User.find_by(id: user.id)).to be_nil
      expect(Dossier.find_by(id: brouillon.id)).to be_nil
      expect(decided.reload).to have_attributes(
        user_id: nil,
        deleted_user_email_never_send: user.email,
        hidden_by_reason: 'user_removed'
      )
    end

    it 'mails the address it was verified on' do
      user.update!(email_verified_at: 1.day.ago)

      expect { subject }.to have_enqueued_mail(UserMailer, :account_deleted).with(user.email)
    end

    it 'mails nothing to an address never verified' do
      user.update!(email_verified_at: nil)

      expect { subject }.not_to have_enqueued_mail(UserMailer, :account_deleted)
    end

    context 'when a dossier was submitted meanwhile' do
      before do
        user.update!(email_verified_at: 1.day.ago)
        brouillon.update_columns(state: Dossier.states.fetch(:en_construction))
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
