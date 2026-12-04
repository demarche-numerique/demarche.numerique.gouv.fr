# frozen_string_literal: true

require 'rails_helper'

RSpec.describe DossierTransfer, type: :model do
  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:dossier) { create(:dossier, user: user) }

  describe 'initiate' do
    subject { DossierTransfer.initiate(other_user.email, [dossier]) }

    it 'should send transfer offer' do
      expect(subject.email).to eq(other_user.email)
      expect(subject.dossiers).to eq([dossier])
      expect(dossier.transfer).to eq(subject)
      expect(dossier.user).to eq(user)
      expect(dossier.transfer_logs.count).to eq(0)
    end

    context 'with a dossier that is invalid at rest' do
      # a fresh instance, so the missing individual is discovered by validation
      let(:dossier) { Dossier.find(dossiers.brouillon.id) }

      before { Individual.where(dossier:).delete_all }

      it 'still attaches the dossier to the transfer' do
        expect(subject).to be_persisted
        expect(dossier.reload.transfer).to eq(subject)
      end
    end

    describe 'accept' do
      let(:transfer_log) { dossier.transfer_logs.first }

      before do
        DossierTransfer.accept(subject.id, other_user)
        dossier.reload
      end

      it 'should transfer dossier' do
        expect(DossierTransfer.count).to eq(0)
        expect(dossier.transfer).to be_nil
        expect(dossier.user).to eq(other_user)
        expect(dossier.transfer_logs.count).to eq(1)
        expect(transfer_log.dossier).to eq(dossier)
        expect(transfer_log.from).to eq(user.email)
        expect(transfer_log.to).to eq(other_user.email)
      end

      context 'with a dossier bound to a FranceConnect+ identity' do
        let(:dossier) { create(:dossier, user:, france_connect_plus_sub: 'previous_owner_sub') }

        it 'unbinds it, for the new owner to bind it' do
          expect(dossier.france_connect_plus_sub).to be_nil
        end
      end
    end

    describe 'accept with suggestions on the dossier or built from it' do
      let(:other_dossier) { create(:dossier, user: other_user) }
      let(:dossier_ids) { [dossier.id, other_dossier.id] }

      subject { DossierTransfer.initiate(other_user.email, [dossier]) }

      before do
        create(:champ_suggestion, dossier:, source_dossier: other_dossier)
        create(:champ_suggestion, dossier: other_dossier, source_dossier: dossier)
        DossierTransfer.accept(subject.id, other_user)
      end

      it 'deletes them on the target and the source side' do
        expect(ChampSuggestion.where(dossier_id: dossier_ids)).to be_empty
        expect(ChampSuggestion.where(source_dossier_id: dossier_ids)).to be_empty
      end
    end

    describe 'with_dossiers' do
      before { subject }

      it { expect(DossierTransfer.with_dossiers.count).to eq(1) }

      context "when dossier deleted" do
        before { dossier.update(hidden_by_user_at: 1.hour.ago) }

        it { expect(DossierTransfer.with_dossiers.count).to eq(0) }
      end
    end
  end

  describe '#destroy_and_nullify' do
    let(:transfer) { create(:dossier_transfer) }
    let(:dossier) { create(:dossier, user: user, transfer: transfer) }
    let(:deleted_dossier) { create(:dossier, user: user, transfer: dossier.transfer) }

    before do
      deleted_dossier.update(hidden_by_user_at: 1.hour.ago)
    end

    it 'nullify transfer relationship on dossier' do
      expect(dossier.transfer).to eq(transfer)
      transfer.destroy_and_nullify
      expect(dossier.reload.transfer).to be_nil
    end
  end

  describe '#destroy_stale' do
    let(:transfer) { create(:dossier_transfer, created_at: 1.month.ago) }
    let(:dossier) { create(:dossier, user: user, transfer: transfer) }
    let(:deleted_dossier) { create(:dossier, user: user, transfer: dossier.transfer) }

    before do
      deleted_dossier.update(hidden_by_user_at: 1.hour.ago)
    end

    it 'nullify the transfer on discarded dossier' do
      DossierTransfer.destroy_stale
      expect(DossierTransfer.count).to eq(0)
    end
  end

  describe "validation" do
    let(:email) { build(:dossier_transfer).email }

    subject { build(:dossier_transfer, email: email) }

    it "factory is valid" do
      expect(subject).to be_valid
    end

    context "when email is blank" do
      let(:email) { "" }

      it "requires a valid email" do
        expect(subject).to be_invalid
      end
    end

    context "when email is not an email" do
      let(:email) { "test" }

      it "requires a valid email" do
        expect(subject).to be_invalid
      end
    end

    context "when email contains spaces and uppercase characters" do
      let(:email) { "  Foo@Example.COM " }

      it "sanitizes the email on assignment" do
        expect(subject.email).to eq("foo@example.com")
      end
    end
  end
end
