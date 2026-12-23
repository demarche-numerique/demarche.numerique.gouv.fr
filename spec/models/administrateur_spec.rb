# frozen_string_literal: true

describe Administrateur, type: :model do
  let(:administration) { create(:administration) }

  it 'define associations' do
    is_expected.to have_many(:commentaire_groupe_gestionnaires)
    is_expected.to have_many(:archives)
    is_expected.to have_many(:exports)
    is_expected.to have_and_belong_to_many(:instructeurs)
    is_expected.to belong_to(:groupe_gestionnaire).optional
  end

  describe "#can_be_deleted?" do
    subject { administrateur.can_be_deleted? }

    context "when the administrateur's procedures have other administrateurs" do
      let!(:administrateur) { administrateurs.blank }
      let!(:autre_administrateur) { create(:administrateur) }
      let!(:procedure) { create(:procedure, administrateurs: [administrateur, autre_administrateur]) }

      it { is_expected.to be true }
    end

    context "when the administrateur has a procedure with dossiers where they is the only admin" do
      let!(:administrateur) { administrateurs.blank }
      let!(:procedure) { create(:procedure_with_dossiers, :published, administrateurs: [administrateur]) }

      it { is_expected.to be false }
    end

    context "when the administrateur has a procedure with dossiers and with other admins" do
      let!(:administrateur) { administrateurs.blank }
      let!(:administrateur2) { create(:administrateur) }
      let!(:procedure) { create(:procedure_with_dossiers, :published, administrateurs: [administrateur, administrateur2]) }

      it { is_expected.to be true }
    end

    context "when the administrateur has a discarded procedure with dossiers" do
      let!(:administrateur) { administrateurs.blank }
      let!(:procedure) { create(:procedure_with_dossiers, :closed, :discarded, administrateurs: [administrateur]) }

      it { is_expected.to be false }
    end

    context "when the administrateur has a procedure without dossiers" do
      let!(:administrateur) { administrateurs.blank }
      let!(:procedure) { create(:procedure, :published, administrateurs: [administrateur]) }

      it { is_expected.to be true }
    end

    context "when the administrateur has no non-draft procedure" do
      let!(:administrateur) { administrateurs.blank }
      let!(:procedure) { create(:procedure_with_dossiers, :draft, administrateurs: [administrateur]) }

      it { is_expected.to be true }
    end
  end

  describe '#merge' do
    # merge semantics depend on the admin's own records: use the seeded blank
    # administrateur, who is guaranteed to own nothing
    let(:new_admin) { administrateurs.blank }
    let(:old_admin) { create(:administrateur) }

    subject { new_admin.merge(old_admin) }

    context 'when the old admin does not exist' do
      let(:old_admin) { nil }

      it { expect { subject }.not_to raise_error }
    end

    context 'when the old admin is the new admin' do
      let(:old_admin) { new_admin }
      let!(:procedure) { create(:procedure, administrateurs: [new_admin]) }

      it 'keeps its procedures' do
        subject
        expect(procedure.reload.administrateurs).to eq([new_admin])
      end
    end

    context 'when the old admin has a procedure' do
      let(:procedure) { create(:procedure) }
      let(:discarded_procedure) { create(:procedure, :discarded) }

      before do
        old_admin.procedures << procedure << discarded_procedure
        subject
        [new_admin, old_admin].map(&:reload)
      end

      it 'transfers the procedure' do
        expect(new_admin.procedures.with_discarded).to match_array([procedure, discarded_procedure])
        expect(old_admin.procedures.with_discarded).to be_empty
      end
    end

    context 'when both admins share a procedure' do
      let(:procedure) { create(:procedure, administrateurs: [old_admin, new_admin]) }

      it 'removes the procedure from the old one' do
        expect(old_admin.procedures).to be_empty
      end
    end

    context 'when the old admin has a service' do
      let(:service) { create(:service, administrateur: old_admin) }

      before do
        service
        subject
        [new_admin, old_admin].map(&:reload)
      end

      it 'transfers the service' do
        expect(new_admin.services).to match_array(service)
      end
    end

    context 'when both admins have a service with the same name' do
      let!(:service_1) { create(:service, nom: 'S', administrateur: old_admin) }
      let!(:service_2) { create(:service, nom: 'S', administrateur: new_admin) }
      let!(:procedure_1) { create(:procedure, service: service_1) }

      it 'removes the service from the old one' do
        subject
        [new_admin, old_admin, service_2].map(&:reload)

        expect(old_admin.services).to be_empty
        expect(service_2.procedures).to include(procedure_1)
      end

      context 'and a discarded procedure use this service' do
        let!(:procedure_1) { create(:procedure, :discarded, service: service_1) }
        let!(:procedure_2) { create(:procedure, :discarded, service: service_1) }

        it 'transfers old service to targeted_administrateur' do
          expect { subject }.not_to raise_error
        end
      end
    end

    context 'when the old admin has an instructeur' do
      let(:instructeur) { create(:instructeur) }

      before do
        old_admin.instructeurs << instructeur
        subject
        [new_admin, old_admin].map(&:reload)
      end

      it 'transfers the instructeur' do
        expect(new_admin.instructeurs).to match_array(instructeur)
        expect(old_admin.instructeurs).to be_empty
      end
    end

    context 'when the old admin has an v3 api token' do
      let(:old_admin) { create(:administrateur, :with_api_token) }

      it 'transferts the api token' do
        token = old_admin.api_tokens.first
        subject
        expect(new_admin.api_tokens.count).to eq 1
        expect(new_admin.api_tokens.first).to eq token
      end
    end

    context 'when the old admin has a full access api token' do
      let(:old_admin) { create(:administrateur, :with_api_token) }
      let!(:old_procedure) { create(:procedure, administrateurs: [old_admin]) }
      let!(:new_procedure) { create(:procedure, administrateurs: [new_admin]) }

      it 'pins the token on the old admin procedures, following their clones' do
        token = old_admin.api_tokens.first
        subject

        token.reload
        expect(token.procedure_ids).to eq([old_procedure.id])
        expect(token.follows_clones).to be true
      end

      context 'and a procedure in the bin' do
        let!(:binned_procedure) { create(:procedure, :discarded, administrateurs: [old_admin]) }

        it 'keeps the binned procedure in the list' do
          token = old_admin.api_tokens.first
          subject

          expect(token.reload.allowed_procedure_ids).to contain_exactly(old_procedure.id, binned_procedure.id)
        end
      end
    end

    context 'when the old admin has an api token on a list of its procedures' do
      let(:old_admin) { create(:administrateur, :with_api_token) }
      let!(:old_procedure) { create(:procedure, administrateurs: [old_admin]) }

      it 'keeps the procedures of the token' do
        token = old_admin.api_tokens.first
        token.update!(allowed_procedure_ids: [old_procedure.id])
        subject

        expect(token.reload.allowed_procedure_ids).to eq([old_procedure.id])
      end
    end

    context 'when one of its tokens is proposed to a co-administrateur' do
      let(:co_admin) { administrateurs.default }
      let!(:api_token) { APIToken.generate(old_admin).first.tap { it.update_column(:transfer_recipient_id, co_admin.id) } }

      it 'withdraws the proposal' do
        subject
        expect(api_token.reload.transfer_recipient).to be_nil
      end
    end

    context 'when the old admin has an old api token' do
      let(:old_admin) { create(:administrateur, :with_api_token) }

      it 'does not transfer the api token' do
        old_admin.api_tokens.first.update(version: 2)
        subject
        expect(new_admin.api_tokens.count).to eq 0
      end
    end

    context 'when both admins share an instructeur' do
      let(:instructeur) { create(:instructeur) }

      before do
        old_admin.instructeurs << instructeur
        new_admin.instructeurs << instructeur
        subject
        [new_admin, old_admin].map(&:reload)
      end

      it 'transfers the instructeur' do
        expect(new_admin.instructeurs).to match_array(instructeur)
        expect(old_admin.instructeurs).to be_empty
      end
    end
  end

  describe '#take_over' do
    let(:new_admin) { create(:administrateur) }
    let(:old_admin) { create(:administrateur) }
    let!(:procedure) { create(:procedure, administrateurs: [old_admin], instructeurs: [old_admin.instructeur]) }
    let!(:other_procedure) { create(:procedure, instructeurs: [old_admin.instructeur]) }

    it "hands the old admin's review groups on its procedures over to the new admin" do
      new_admin.take_over(old_admin)

      expect(procedure.reload.administrateurs).to eq([new_admin])
      expect(procedure.defaut_groupe_instructeur.instructeurs).to eq([new_admin.instructeur])
      expect(other_procedure.defaut_groupe_instructeur.instructeurs).to eq([old_admin.instructeur])
    end

    it 'does nothing when the old admin is the new admin' do
      old_admin.take_over(old_admin)

      expect(procedure.defaut_groupe_instructeur.instructeurs).to eq([old_admin.instructeur])
    end
  end

  describe 'unused' do
    subject { Administrateur.unused }

    let(:new_admin) { administrateurs.blank }
    let(:unused_admin) { create(:administrateur, :with_api_token) }

    before do
      new_admin.user.update(current_sign_in_at: (6.months - 1.day).ago)
      unused_admin.user.update(current_sign_in_at: (6.months + 1.day).ago)
    end

    it { is_expected.to match([unused_admin]) }

    context 'when the admin came back after more than six months' do
      before { unused_admin.user.update(last_sign_in_at: 7.months.ago, current_sign_in_at: 1.day.ago) }

      it { is_expected.to be_empty }
    end

    context 'when the account was emptied by its migration to ProConnect' do
      before { ProConnectMigration.create!(user: unused_admin.user, source_email: unused_admin.user.email, state: :granted, shared: true, pro_connect_email: 'camille.dupont@exemple.fr') }

      it { is_expected.to be_empty }
    end

    context 'with a hidden procedure' do
      let(:procedure) { create(:procedure, hidden_at: 1.month.ago) }

      before { unused_admin.procedures << procedure }

      it { is_expected.to be_empty }
    end

    context 'with a with_api_token on api v1' do
      before { unused_admin.api_tokens.first.touch(:last_v1_authenticated_at) }

      it { is_expected.to be_empty }
    end

    context 'with a with_api_token on api v2' do
      before { unused_admin.api_tokens.first.touch(:last_v2_authenticated_at) }

      it { is_expected.to be_empty }
    end

    context 'with a service' do
      let(:service) { create(:service) }

      before { unused_admin.services << service }

      it { is_expected.to be_empty }
    end

    context 'with a custom longer threshold period' do
      before { stub_const("Administrateur::UNUSED_ADMIN_THRESHOLD", 7.months) }

      it { is_expected.to be_empty }
    end

    context 'with a custom shorter threshold period' do
      before { stub_const("Administrateur::UNUSED_ADMIN_THRESHOLD", 5.months) }

      it { is_expected.to match_array([new_admin, unused_admin]) }
    end
  end

  describe 'zones' do
    let(:admin) { administrateurs.blank }
    let(:zone1) { create(:zone) }
    let(:zone2) { create(:zone) }
    let!(:procedure) { create(:procedure, administrateurs: [admin], zones: [zone1, zone2]) }

    it 'return zones of procedures that the admin is associated' do
      expect(admin.zones).to eq [zone1, zone2]
    end
  end

  describe "#unread_commentaires?" do
    context "commentaire_seen_at is nil" do
      let(:gestionnaire) { create(:gestionnaire) }
      let(:administrateur) { administrateurs.default }
      let(:groupe_gestionnaire) { create(:groupe_gestionnaire, gestionnaires: [gestionnaire]) }
      let!(:commentaire_groupe_gestionnaire) { create(:commentaire_groupe_gestionnaire, groupe_gestionnaire: groupe_gestionnaire, sender: administrateur, gestionnaire: gestionnaire, created_at: 12.hours.ago) }

      it do
        expect(administrateur.unread_commentaires?).to eq true
      end
    end

    context "commentaire_seen_at before last commentaire" do
      let(:gestionnaire) { create(:gestionnaire) }
      let(:administrateur) { create(:administrateur, commentaire_seen_at: 1.day.ago) }
      let(:groupe_gestionnaire) { create(:groupe_gestionnaire, gestionnaires: [gestionnaire]) }
      let!(:commentaire_groupe_gestionnaire) { create(:commentaire_groupe_gestionnaire, groupe_gestionnaire: groupe_gestionnaire, sender: administrateur, gestionnaire: gestionnaire, created_at: 12.hours.ago) }

      it do
        expect(administrateur.unread_commentaires?).to eq true
      end
    end

    context "commentaire_seen_at after last commentaire" do
      let(:gestionnaire) { create(:gestionnaire) }
      let(:administrateur) { create(:administrateur, commentaire_seen_at: 1.hour.ago) }
      let(:groupe_gestionnaire) { create(:groupe_gestionnaire, gestionnaires: [gestionnaire]) }
      let!(:commentaire_groupe_gestionnaire) { create(:commentaire_groupe_gestionnaire, groupe_gestionnaire: groupe_gestionnaire, sender: administrateur, gestionnaire: gestionnaire, created_at: 12.hours.ago) }

      it do
        expect(administrateur.unread_commentaires?).to eq false
      end
    end
  end

  describe "#mark_commentaire_as_seen" do
    let(:now) { Time.zone.now.beginning_of_minute }
    let(:gestionnaire) { create(:gestionnaire) }
    let(:administrateur) { administrateurs.default }
    let(:groupe_gestionnaire) { create(:groupe_gestionnaire, gestionnaires: [gestionnaire]) }
    let!(:commentaire_groupe_gestionnaire) { create(:commentaire_groupe_gestionnaire, groupe_gestionnaire: groupe_gestionnaire, sender: administrateur, created_at: 12.hours.ago) }

    before do
      travel_to(now) do
        administrateur.mark_commentaire_as_seen
      end
    end

    it { expect(administrateur.commentaire_seen_at).to eq now }
  end

  describe 'when an administrateur is destroyed' do
    let(:administrateur) { administrateurs.blank }
    let!(:export) { create(:export, user_profile: administrateur) }
    let!(:archive) { create(:archive, user_profile: administrateur) }

    it 'destroys its exports and archives' do
      administrateur.destroy!

      expect(Export.exists?(export.id)).to eq(false)
      expect(Archive.exists?(archive.id)).to eq(false)
    end
  end

  describe '#registration_state' do
    let(:administrateur) { administrateurs.blank }
    let(:user) { administrateur.user }

    before { allow(ProConnectService).to receive(:enabled?).and_return(true) }

    subject { administrateur.registration_state }

    context 'when the administrateur has already signed in' do
      before { user.update!(last_sign_in_at: Time.zone.now) }

      it { is_expected.to eq('Actif') }
    end

    context 'when the password invitation is still valid' do
      before { user.send(:set_reset_password_token) }

      it { is_expected.to eq('En attente') }
    end

    context 'when the password invitation has expired' do
      it { is_expected.to eq('Expiré') }
    end

    context 'when the administrateur was invited through ProConnect' do
      before { administrateur.update!(pro_connect_required_at: Time.zone.now) }

      it { is_expected.to eq('En attente') }
    end
  end

  describe '#pro_connect_required?' do
    let(:administrateur) { administrateurs.blank }

    before { allow(ProConnectService).to receive(:enabled?).and_return(true) }

    subject { administrateur.pro_connect_required? }

    it { is_expected.to be false }

    context 'when the administrateur was created with ProConnect required' do
      before { administrateur.update!(pro_connect_required_at: Time.zone.now) }

      it { is_expected.to be true }

      context 'but ProConnect is not enabled on this instance' do
        before { allow(ProConnectService).to receive(:enabled?).and_return(false) }

        it { is_expected.to be false }
      end
    end

    context 'when ProConnect is required for all administrateurs' do
      before { Flipper.enable(:pro_connect_required_for_all_administrateurs) }

      it { is_expected.to be true }
    end

    context 'when the administrateur is exempted' do
      before do
        administrateur.update!(pro_connect_required_at: Time.zone.now)
        Flipper.enable(:pro_connect_required_for_all_administrateurs)
        Flipper.enable_actor(:administrateur_pro_connect_exempted, administrateur.user)
      end

      it { is_expected.to be false }
    end
  end
end
