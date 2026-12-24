# frozen_string_literal: true

describe User, type: :model do
  describe 'email normalization' do
    it 'sanitizes the email on assignment' do
      user = User.new(email: '  Foo@Example.COM ')
      expect(user.email).to eq('foo@example.com')
    end
  end

  describe '#after_confirmation' do
    let(:email) { 'mail@beta.gouv.fr' }
    let!(:invite) { create(:invite, email: email) }
    let!(:invite2) { create(:invite, email: email) }
    let(:user) do
      create(:user,
        email: email,
        password: SECURE_PASSWORD,
        confirmation_token: '123',
        confirmed_at: nil)
    end

    it 'when confirming a user, it links the pending invitations to this user' do
      expect(user.invites.size).to eq(0)
      user.confirm
      expect(user.reload.invites.size).to eq(2)
    end
  end

  describe '#owns?' do
    let(:owner) { create(:user) }
    let(:dossier) { create(:dossier, user: owner) }
    let(:invite_user) { create(:user) }
    let(:invite_instructeur) { create(:user) }

    subject { user.owns?(dossier) }

    context 'when user is owner' do
      let(:user) { owner }

      it { is_expected.to be_truthy }
    end

    context 'when user was invited by user' do
      before do
        create(:invite, dossier: dossier, user: invite_user)
      end

      let(:user) { invite_user }

      it { is_expected.to be_falsy }
    end

    context 'when user is quidam' do
      let(:user) { create(:user) }

      it { is_expected.to be_falsey }
    end
  end

  describe '#invite?' do
    let(:dossier) { create :dossier }
    let(:invite_user) { create(:user) }

    subject { -> (dossier) { invite_user.invite?(dossier) } }

    context 'when user is invite at the dossier' do
      before do
        create :invite, dossier_id: dossier.id, user: invite_user
      end

      it { expect(subject.call(dossier)).to be_truthy }
    end

    context 'when user is not invite at the dossier' do
      it { expect(subject.call(dossier)).to be_falsey }
    end
  end

  describe '#owns_or_invite?' do
    let(:owner) { create(:user) }
    let(:dossier) { create(:dossier, user: owner) }
    let(:invite_user) { create(:user) }
    let(:invite_instructeur) { create(:user) }

    subject { user.owns_or_invite?(dossier) }

    context 'when user is owner' do
      let(:user) { owner }

      it { is_expected.to be_truthy }
    end

    context 'when user was invited by user' do
      before do
        create(:invite, dossier: dossier, user: invite_user)
      end

      let(:user) { invite_user }

      it { is_expected.to be_truthy }
    end

    context 'when user is quidam' do
      let(:user) { create(:user) }

      it { is_expected.to be_falsey }
    end
  end

  describe '.create_or_promote_to_instructeur' do
    let(:email) { 'inst1@gmail.com' }
    let(:password) { SECURE_PASSWORD }
    let(:admins) { [] }

    subject { User.create_or_promote_to_instructeur(email, password, administrateurs: admins) }

    context 'without an existing user' do
      it do
        user = subject
        expect(user.valid_password?(password)).to be true
        expect(user.confirmed_at).to be_present
        expect(user.email_verified_at).not_to be_present
        expect(user.instructeur).to be_present
      end

      context 'with an administrateur' do
        let(:admins) { [administrateurs.default] }

        it do
          user = subject
          expect(user.instructeur.administrateurs).to eq(admins)
        end
      end
    end

    context 'with an existing user' do
      before { create(:user, email: email, password: SECURE_PASSWORD) }

      it 'keeps the previous password' do
        user = subject
        expect(user.valid_password?(SECURE_PASSWORD)).to be true
        expect(user.instructeur).to be_present
      end

      it 'unlinks its FranceConnect identities, and signs their sessions out' do
        user = User.find_by!(email:)
        create(:france_connect_information, user:)
        via_france_connect = user.open_user_session!('a browser', login_method: :france_connect)
        via_password = user.open_user_session!('another browser', login_method: :password)

        subject

        expect(user.france_connect_informations.reload).to be_empty
        expect(via_france_connect.reload.revoked_reason).to eq('france_connect_unlinked')
        expect(via_password.reload.revoked_at).to be_nil
      end

      context 'with an existing instructeur' do
        let(:old_admins) { [administrateurs.default] }
        let(:admins) { [create(:administrateur)] }
        let!(:instructeur) { create(:instructeur, email: 'i@mail.com', administrateurs: old_admins) }

        before do
          User
            .find_by(email: email)
            .update!(instructeur: instructeur)
        end

        it 'keeps the existing instructeurs and adds administrateur' do
          user = subject
          expect(user.instructeur).to eq(instructeur)
          expect(user.instructeur.administrateurs).to match_array(old_admins + admins)
        end
      end
    end

    context 'with an invalid email' do
      let(:email) { 'invalid' }

      it 'does not build an instructeur' do
        user = subject
        expect(user.valid?).to be false
        expect(user.instructeur).to be_nil
      end
    end
  end

  describe '.create_or_promote_to_expert' do
    let(:email) { 'exp1@gmail.com' }
    let(:password) { 'un super expert !' }

    subject { User.create_or_promote_to_expert(email, password) }

    context 'with an invalid email' do
      let(:email) { 'invalid' }

      it 'does not build an expert' do
        user = subject
        expect(user.valid?).to be false
        expect(user.expert).to be_nil
      end
    end

    context 'without an existing user' do
      it do
        user = subject
        expect(user.valid_password?(password)).to be true
        expect(user.confirmed_at).to be_present
        expect(user.email_verified_at).to be_nil
        expect(user.expert).to be_present
      end
    end

    context 'with an existing user' do
      before { create(:user, email: email, password: SECURE_PASSWORD) }

      it 'keeps the previous password' do
        user = subject
        expect(user.valid_password?(SECURE_PASSWORD)).to be true
        expect(user.expert).to be_present
      end

      context 'with an existing expert' do
        let!(:expert) { Expert.create }

        before do
          User
            .find_by(email: email)
            .update!(expert: expert)
        end

        it 'keeps the existing experts' do
          user = subject
          expect(user.expert).to eq(expert)
        end
      end
    end

    context 'when find_or_create_by hits RecordNotUnique inside an outer transaction (concurrent jobs race)' do
      let!(:existing_user) { create(:user, email: email) }

      before do
        # Reproducing the production race requires two stubs:
        #   1. valid? → true bypasses Devise :validatable uniqueness so the
        #      INSERT actually reaches PG and trips the users.email unique
        #      index, raising ActiveRecord::RecordNotUnique.
        #   2. Relation#find_by({email: email}) → nil bypasses
        #      find_or_create_by's initial find_by short-circuit; otherwise it
        #      returns existing_user immediately and the buggy rescue path is
        #      never exercised. find_by! (used in the rescue) is a different
        #      method and stays live, so the SQL still executes.
        allow_any_instance_of(User).to receive(:valid?).and_return(true)
        allow_any_instance_of(ActiveRecord::Relation).to receive(:find_by).and_wrap_original do |original, *args|
          args.first == { email: email } ? nil : original.call(*args)
        end
      end

      it 'recovers via where.lock.find_by! without raising FOR UPDATE on outer join' do
        # With User.default_scope { eager_load(:instructeur, :administrateur, :expert) },
        # the rescue path's `where(email:).lock.find_by!(email:)` produces
        # FOR UPDATE on the nullable side of LEFT OUTER JOINs, which PG
        # refuses with PG::FeatureNotSupported. The fix neutralises the
        # default_scope via User.unscope(:eager_load).
        user = nil
        expect {
          ActiveRecord::Base.transaction do
            user = User.create_or_promote_to_expert(email, password)
          end
        }.not_to raise_error

        expect(user).to be_persisted
        expect(user.id).to eq(existing_user.id)
      end
    end
  end

  describe '.create_or_promote_to_gestionnaire' do
    let(:email) { 'inst1@gmail.com' }
    let(:password) { 'un super p1ssw0rd !' }

    subject { User.create_or_promote_to_gestionnaire(email, password) }

    it 'creates a gestionnaire with unverified email' do
      user = subject
      expect(user.email_verified_at).to be_nil
      expect(user.reload.gestionnaire?).to be true
    end
  end

  describe '.create_or_promote_to_administrateur' do
    subject { User.create_or_promote_to_administrateur('nouvel-admin@exemple.fr', SECURE_PASSWORD) }

    before { freeze_time }

    context 'when ProConnect is enabled on this instance' do
      before { allow(ProConnectService).to receive(:enabled?).and_return(true) }

      it 'creates an administrateur who must use ProConnect' do
        expect(subject.administrateur.pro_connect_required_at).to eq(Time.zone.now)
      end
    end

    context 'when ProConnect is not enabled on this instance' do
      before { allow(ProConnectService).to receive(:enabled?).and_return(false) }

      it 'creates an administrateur who may use a password' do
        expect(subject.administrateur.pro_connect_required_at).to be_nil
      end
    end
  end

  describe 'invite_administrateur!' do
    let(:super_admin) { create(:super_admin) }
    let(:administrateur) { administrateurs.default }
    let(:user) { administrateur.user }

    let(:mailer_double) { double('mailer', deliver_later: true) }

    before { allow(AdministrationMailer).to receive(:invite_admin).and_return(mailer_double) }

    subject { user.invite_administrateur! }

    context 'when the user is inactif' do
      before { subject }

      it { expect(AdministrationMailer).to have_received(:invite_admin).with(user, kind_of(String)) }
    end

    context 'when the user is actif' do
      before do
        user.update(last_sign_in_at: Time.zone.now)
        subject
      end

      it 'receives an invitation to update its password' do
        expect(AdministrationMailer).to have_received(:invite_admin).with(user, kind_of(String))
      end
    end

    context 'when the administrateur must use ProConnect' do
      before do
        allow(ProConnectService).to receive(:enabled?).and_return(true)
        administrateur.update!(pro_connect_required_at: Time.zone.now)
        allow(AdministrationMailer).to receive(:invite_admin_via_pro_connect).and_return(mailer_double)
      end

      it 'receives a ProConnect invitation without any reset password token' do
        expect { subject }.not_to change { user.reload.reset_password_token }

        expect(AdministrationMailer).to have_received(:invite_admin_via_pro_connect).with(user)
        expect(AdministrationMailer).not_to have_received(:invite_admin)
      end
    end
  end

  describe 'invite_gestionnaire!' do
    let(:administrateur) { administrateurs.default }
    let(:user) { administrateur.user }
    let(:groupe_gestionnaire) { create(:groupe_gestionnaire) }
    let(:mailer_double) { double('mailer', deliver_later: true) }

    before do
      allow(UserMailer).to receive(:invite_gestionnaire).and_return(mailer_double)
      allow(UserMailer).to receive(:invite_gestionnaire_via_pro_connect).and_return(mailer_double)
    end

    subject { user.invite_gestionnaire!(groupe_gestionnaire) }

    it 'receives an invitation to choose a password' do
      subject

      expect(UserMailer).to have_received(:invite_gestionnaire).with(user, kind_of(String), groupe_gestionnaire)
    end

    context 'when the administrateur must use ProConnect' do
      before do
        allow(ProConnectService).to receive(:enabled?).and_return(true)
        administrateur.update!(pro_connect_required_at: Time.zone.now)
      end

      it 'receives a ProConnect invitation without any reset password token' do
        expect { subject }.not_to change { user.reload.reset_password_token }

        expect(UserMailer).to have_received(:invite_gestionnaire_via_pro_connect).with(user, groupe_gestionnaire)
        expect(UserMailer).not_to have_received(:invite_gestionnaire)
      end
    end
  end

  describe '#send_reset_password_instructions' do
    let(:administrateur) { administrateurs.default }
    let(:user) { administrateur.user }

    subject { user.send_reset_password_instructions }

    it 'sends the Devise instructions' do
      expect { subject }.to have_enqueued_mail(DeviseUserMailer, :reset_password_instructions)
    end

    context 'when the administrateur must use ProConnect' do
      before do
        allow(ProConnectService).to receive(:enabled?).and_return(true)
        administrateur.update!(pro_connect_required_at: Time.zone.now)
      end

      it 'sends to ProConnect without any reset password token' do
        expect { subject }.to have_enqueued_mail(UserMailer, :reset_password_via_pro_connect)
          .and not_change { user.reload.reset_password_token }
      end
    end
  end

  describe '#active?' do
    let!(:user) { create(:user) }

    subject { user.active? }

    context 'when the user has never signed in' do
      before { user.update(last_sign_in_at: nil) }

      it { is_expected.to be false }
    end

    context 'when the user has already signed in' do
      before { user.update(last_sign_in_at: Time.zone.now) }

      it { is_expected.to be true }
    end
  end

  describe '#update_tracked_fields' do
    it 'resets inactive_close_to_expiration_notice_sent_at on sign in' do
      user = create(:user, inactive_close_to_expiration_notice_sent_at: 1.week.ago)

      user.update_tracked_fields!(instance_double(ActionDispatch::Request, remote_ip: '127.0.0.1'))

      expect(user.kept_after_deletion_notice?).to be(true)
      expect(user.reload.inactive_close_to_expiration_notice_sent_at).to be_nil
    end
  end

  describe '#crisp_segments' do
    it 'returns user roles or usager by default' do
      user = create(:user)
      expect(user.crisp_segments).to eq(['usager'])

      user.create_instructeur!
      user.create_administrateur!
      expect(user.crisp_segments).to contain_exactly('administrateur', 'instructeur')
    end
  end

  describe '#can_be_deleted?' do
    let(:user) { create(:user) }
    let(:administrateur) { administrateurs.default }
    let(:instructeur) { create(:instructeur) }
    let(:expert) { create(:expert) }

    subject { user.can_be_deleted? }

    context 'when the user has a dossier in instruction' do
      let!(:dossier) { create(:dossier, :en_instruction, user: user) }

      it { is_expected.to be true }
    end

    context 'when the user has no dossier in instruction' do
      it { is_expected.to be true }
    end

    context 'when the user is an administrateur' do
      it 'cannot be deleted' do
        expect(administrateur.user.can_be_deleted?).to be_falsy
      end
    end

    context 'when the user is an instructeur' do
      it 'cannot be deleted' do
        expect(instructeur.user.can_be_deleted?).to be_falsy
      end
    end

    context 'when the user is an expert' do
      context 'with an answered avis' do
        it 'cannot be deleted' do
          expect(experts.default.user.can_be_deleted?).to be false
        end
      end

      context 'with an unanswered avis only' do
        it 'can be deleted' do
          expect(experts.second.user.can_be_deleted?).to be true
        end
      end

      context 'without any procedure nor avis' do
        it 'can be deleted' do
          expect(expert.user.can_be_deleted?).to be true
        end
      end
    end
  end

  describe '#deletion_blockers' do
    it 'is empty for a plain usager' do
      expect(create(:user).deletion_blockers).to be_empty
    end

    it 'names the roles, then what still names the expert' do
      user = administrateurs.default.user

      expect(user.deletion_blockers.keys).to eq([:administrateur, :instructeur])
      expect(user.deletion_blockers[:administrateur]).to eq(administrateurs.default)
    end

    it 'merges the expert blockers' do
      expect(experts.default.user.deletion_blockers.keys).to eq([:answered_avis])
    end
  end

  describe '#delete_and_keep_track_dossiers_also_delete_user' do
    let(:super_admin) { create(:super_admin) }
    let(:user) { create(:user) }
    let(:reason) { :user_removed }
    context 'without a dossier with processing strted' do
      let!(:dossier_en_construction) { create(:dossier, :en_construction, user: user) }
      let!(:dossier_brouillon) { create(:dossier, user: user) }

      context 'without a discarded dossier' do
        it "keep track of dossiers and delete user" do
          user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)

          expect(DeletedDossier.find_by(dossier_id: dossier_en_construction)).to be_present
          expect(DeletedDossier.find_by(dossier_id: dossier_brouillon)).to be_nil
          expect(User.find_by(id: user.id)).to be_nil
        end
      end

      context 'with a deleted dossier' do
        let(:dossier_to_delete) { create(:dossier, :en_construction, user: user) }
        let!(:dossier_from_another_user) { create(:dossier, :en_construction, user: create(:user)) }

        it "keep track of dossiers and delete user" do
          dossier_to_delete.hide_and_keep_track!(user, :user_request)
          user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)

          expect(DeletedDossier.find_by(dossier_id: dossier_en_construction)).to be_present
          expect(DeletedDossier.find_by(dossier_id: dossier_brouillon)).to be_nil
          expect(Dossier.find_by(id: dossier_from_another_user.id)).to be_present
          expect(User.find_by(id: user.id)).to be_nil
        end
      end
    end

    context 'with dossiers with processing started' do
      let!(:dossier_en_instruction) { create(:dossier, :en_instruction, user: user) }
      let!(:dossier_termine) { create(:dossier, :accepte, user: user) }

      it "keep track of dossiers and delete user" do
        user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)

        expect(dossier_en_instruction.reload).to be_present
        expect(dossier_en_instruction.user).to be_nil
        expect(dossier_en_instruction.user_email_for(:display)).to eq(user.email)
        expect { dossier_en_instruction.user_email_for(:notification) }.to raise_error(RuntimeError)

        expect(dossier_termine.reload).to be_present
        expect(dossier_termine.user).to be_nil
        expect(dossier_termine.user_email_for(:display)).to eq(user.email)
        expect(dossier_termine.valid?).to be_truthy
        expect { dossier_termine.user_email_for(:notification) }.to raise_error(RuntimeError)

        expect(User.find_by(id: user.id)).to be_nil
        expect(FranceConnectInformation.where(user_id: user.id)).to be_empty
      end
    end

    context 'with a decided dossier already in the trash' do
      let!(:dossier_termine) { create(:dossier, :accepte, user:) }
      let(:hidden_at) { 3.days.ago.change(usec: 0) }

      before { dossier_termine.update_columns(hidden_by_user_at: hidden_at, hidden_by_reason: 'user_request') }

      it 'keeps the date and reason it was trashed with' do
        user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)

        expect(dossier_termine.reload).to have_attributes(hidden_by_user_at: hidden_at, hidden_by_reason: 'user_request')
      end
    end

    context 'with a submitted dossier already in the trash' do
      let!(:dossier) { create(:dossier, :en_construction, user:) }
      let(:hidden_at) { 3.days.ago.change(usec: 0) }

      before { dossier.update_columns(hidden_by_user_at: hidden_at, hidden_by_reason: 'user_request') }

      it 'records its deletion with the date and reason it was trashed with' do
        user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)

        expect(DeletedDossier.find_by(dossier_id: dossier.id)).to have_attributes(deleted_at: hidden_at, reason: 'user_request')
      end
    end

    context 'with a submitted dossier followed by an instructeur' do
      let!(:dossier) { create(:dossier, :en_construction, user:) }
      let(:instructeur) { create(:instructeur, groupe_instructeurs: [dossier.procedure.defaut_groupe_instructeur]) }

      before do
        create(:instructeurs_procedure, instructeur:, procedure: dossier.procedure, instant_email_dossier_deletion: true)
        dossier.followers_instructeurs << instructeur
      end

      it 'tells the instructeur that the dossier was deleted' do
        user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)
        perform_enqueued_jobs

        expect(ActionMailer::Base.deliveries.map(&:to)).to include([instructeur.email])
      end
    end

    context 'with a submitted dossier invalid at rest, whose purge fails' do
      let!(:dossier) { create(:dossier, :en_construction, :with_individual, user:) }

      before { dossier.individual.delete }

      it 'refuses to delete the user and keeps the dossier attached' do
        expect { user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:) }
          .to raise_error("Cannot delete this user: dossier #{dossier.id} could not be purged")

        expect(dossier.reload.user_id).to eq(user.id)
      end
    end

    context 'with fci' do
      let!(:user) { create(:user, france_connect_informations: [build(:france_connect_information), build(:france_connect_information)]) }
      let(:reason) { :user_expired }
      subject { user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:) }

      it { expect { subject }.not_to raise_error }
      it { expect { subject }.to change { FranceConnectInformation.count }.from(2).to(0) }
      it { expect { subject }.to change { User.count }.by(-1) }
    end

    context 'when the user is an expert only attached to a discarded procedure' do
      let(:procedure) { create(:procedure) }
      let(:expert) { create(:expert, user:) }

      before do
        create(:experts_procedure, expert:, procedure:)
        procedure.discard!
      end

      it 'deletes the user along with its expert role' do
        user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)

        expect(User.find_by(id: user.id)).to be_nil
        expect(Expert.find_by(id: expert.id)).to be_nil
        expect(ExpertsProcedure.where(expert_id: expert.id)).to be_empty
      end

      # An avis answered after the check: its foreign key rolls the deletion back.
      context 'when an answered avis appears after the check' do
        let!(:avis) { create(:avis, :with_answer, experts_procedure: create(:experts_procedure, expert:, procedure: procedures.individual)) }

        before { allow(user).to receive(:can_be_deleted?).and_return(true) }

        it 'keeps the user and the avis' do
          expect { user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:) }
            .to raise_error(ActiveRecord::InvalidForeignKey)

          expect(User.find_by(id: user.id)).to be_present
          expect(Avis.find_by(id: avis.id)).to be_present
        end
      end
    end

    context 'when the user is an expert with an unanswered avis' do
      let(:expert) { create(:expert, user:) }
      let(:experts_procedure) { create(:experts_procedure, expert:, procedure: procedures.individual) }
      let!(:avis) { create(:avis, dossier: dossiers.en_instruction, experts_procedure:) }

      it 'deletes the user, its expert role, the link and the avis' do
        user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)

        expect(User.find_by(id: user.id)).to be_nil
        expect(Expert.find_by(id: expert.id)).to be_nil
        expect(ExpertsProcedure.find_by(id: experts_procedure.id)).to be_nil
        expect(Avis.find_by(id: avis.id)).to be_nil
      end
    end

    context 'when the deletion comes from the expiration job' do
      let(:reason) { :user_expired }
      let!(:dossier) { create(:dossier, :en_construction, user:) }

      it 'records that reason on the deleted dossier' do
        user.delete_and_keep_track_dossiers_also_delete_user(super_admin, reason:)

        expect(DeletedDossier.find_by(dossier_id: dossier.id).reason).to eq('user_expired')
      end
    end
  end

  describe '#password_complexity' do
    # This password list is sorted by password complexity, according to zxcvbn (used for complexity evaluation)
    # 0 - too guessable: risky password. (guesses < 10^3)
    # 1 - very guessable: protection from throttled online attacks. (guesses < 10^6)
    # 2 - somewhat guessable: protection from unthrottled online attacks. (guesses < 10^8)
    # 3 - safely unguessable: moderate protection from offline slow-hash scenario. (guesses < 10^10)
    # 4 - very unguessable: strong protection from offline slow-hash scenario. (guesses >= 10^10)
    passwords = ['000000000000', '123456789123', '123456789 123', 'lesdémarches', '{My-$3cure-p4ssWord}']
    min_complexity = PASSWORD_COMPLEXITY_FOR_ADMIN

    subject do
      user.valid?
      user.errors.full_messages
    end

    context 'for administrateurs' do
      let(:user) { build(:user, email: 'nouvel-admin@exemple.fr', password: password, administrateur: build(:administrateur, user: nil)) }

      context 'when the password is too short' do
        let(:password) { 's' * (PASSWORD_MIN_LENGTH - 1) }

        it 'reports an error about password length (but not about complexity)' do
          expect(subject).to eq(["Le champ « Mot de passe » est trop court. Saisir un mot de passe avec au moins 12 caractères"])
        end
      end

      passwords[0..(min_complexity - 1)].each do |simple_password|
        context 'when the password is long enough, but too simple' do
          let(:password) { simple_password }

          it { expect(subject).to eq(["Le champ « Mot de passe » n’est pas assez complexe. Saisir un mot de passe plus complexe"]) }
        end
      end

      context 'when the password is long and complex' do
        let(:password) { passwords[min_complexity] }

        it { expect(subject).to be_empty }
      end
    end

    context 'for simple users' do
      let(:user) { build(:user, email: 'user@exemple.fr', password: password) }

      context 'when the password is too short' do
        let(:password) { 's' * (PASSWORD_MIN_LENGTH - 1) }

        it 'reports an error about password length (but not about complexity)' do
          expect(subject).to eq(["Le champ « Mot de passe » est trop court. Saisir un mot de passe avec au moins 12 caractères"])
        end
      end

      context 'when the password is long enough, but simple' do
        let(:password) { 'simple-password' }
        it { expect(subject).to eq(["Le champ « Mot de passe » n’est pas assez complexe. Saisir un mot de passe plus complexe"]) }
      end

      context 'when the password is long and complex' do
        let(:password) { passwords[min_complexity] }

        it { expect(subject).to be_empty }
      end
    end
  end

  describe '#merge' do
    let(:old_user) { create(:user) }
    let(:targeted_user) { create(:user) }

    subject { targeted_user.merge(old_user) }
    context 'merge myself' do
      it 'fails' do
        expect { old_user.merge(old_user) }.to raise_error 'Merging same user, no way'
      end
    end
    context 'and the old account has some stuff' do
      let!(:dossier) { create(:dossier, user: old_user) }
      let!(:hidden_dossier) { create(:dossier, user: old_user, hidden_by_user_at: 1.hour.ago) }
      let!(:invite) { create(:invite, user: old_user) }
      let!(:merge_log) { MergeLog.create(user: old_user, from_user_id: 1, from_user_email: 'a') }

      it 'transfers the dossier' do
        subject

        expect(targeted_user.dossiers).to contain_exactly(dossier, hidden_dossier)
        expect(targeted_user.invites).to match([invite])
        expect(targeted_user.merge_logs.first).to eq(merge_log)

        added_merge_log = targeted_user.merge_logs.last
        expect(added_merge_log.from_user_id).to eq(old_user.id)
        expect(added_merge_log.from_user_email).to eq(old_user.email)
      end
    end

    context 'and the old account belongs to an instructeur, expert and administrateur' do
      let!(:expert) { create(:expert, user: old_user) }
      let!(:administrateur) { create(:administrateur, user: old_user) }
      let!(:instructeur) { old_user.instructeur }

      it 'transfers instructeur account' do
        subject
        targeted_user.reload

        expect(targeted_user.instructeur).to match(instructeur)
        expect(targeted_user.administrateur).to match(administrateur)
        expect(targeted_user.expert).to match(expert)
      end

      context 'and the targeted account owns an instructeur and expert as well' do
        let!(:targeted_administrateur) { create(:administrateur, user: targeted_user) }
        let!(:targeted_instructeur) { targeted_user.instructeur }
        let!(:targeted_expert) { create(:expert, user: targeted_user) }

        it 'merge the account' do
          expect(targeted_instructeur).to receive(:merge).with(instructeur)
          expect(targeted_expert).to receive(:merge).with(expert)
          expect(targeted_administrateur).to receive(:merge).with(administrateur)

          subject

          expect { instructeur.reload }.to raise_error(ActiveRecord::RecordNotFound)
          expect { expert.reload }.to raise_error(ActiveRecord::RecordNotFound)
          expect { administrateur.reload }.to raise_error(ActiveRecord::RecordNotFound)
          expect { old_user.reload }.to raise_error(ActiveRecord::RecordNotFound)
        end
      end
    end

    context 'and the old account has a deleted_dossier' do
      let!(:deleted_dossier) { create(:deleted_dossier, user_id: old_user.id) }

      it 'transfers the deleted_dossier' do
        subject

        expect(deleted_dossier.reload.user_id).to eq(targeted_user.id)
      end
    end

    context 'and the old account has a contact_form' do
      let!(:contact_form) { create(:contact_form, user: old_user) }

      it 'transfers the contact_form' do
        subject

        expect(contact_form.reload.user).to eq(targeted_user)
      end
    end

    context 'and the old account had targeted_user_links' do
      let(:expert) { create(:expert, user: old_user) }
      let(:expert_procedure) { create(:experts_procedure, expert: expert) }
      let!(:targeted_user_link) { create(:targeted_user_link, user: old_user, target_model: create(:avis, experts_procedure: expert_procedure)) }

      it 'transfers the targeted_user_link' do
        subject
        targeted_user.reload
        expect(targeted_user.targeted_user_links).to include(targeted_user_link)
      end
    end
  end

  describe '#absorb' do
    let(:old_user) { administrateurs.default.user }
    let(:targeted_user) { users.usager }

    it 'takes the roles over and leaves the old account without any' do
      administrateur = old_user.administrateur

      targeted_user.absorb(old_user)

      expect(administrateur.reload.user).to eq(targeted_user)
      expect(User.find(old_user.id)).to have_attributes(administrateur: nil, instructeur: nil)
    end
  end

  describe '#dossier_transfers_received_pending' do
    let(:user) { create(:user, email: 'destinataire@example.com') }
    let(:expediteur) { create(:user) }

    let!(:dossier_received) do
      d = create(:dossier, :en_construction, user: expediteur)
      transfer = DossierTransfer.create(email: 'destinataire@example.com', dossiers: [d])
      d.update!(dossier_transfer_id: transfer.id)
      d
    end

    let!(:dossier_for_other_email) do
      d = create(:dossier, :en_construction, user: expediteur)
      transfer = DossierTransfer.create(email: 'autre@example.com', dossiers: [d])
      d.update!(dossier_transfer_id: transfer.id)
      d
    end

    let!(:dossier_without_transfer) { create(:dossier, :en_construction, user: expediteur) }

    subject { user.dossier_transfers_received_pending }

    it 'includes dossiers transferred to user email' do
      expect(subject).to include(dossier_received)
    end

    it 'excludes dossiers transferred to other emails' do
      expect(subject).not_to include(dossier_for_other_email)
    end

    it 'excludes dossiers without transfer' do
      expect(subject).not_to include(dossier_without_transfer)
    end

    it 'excludes dossiers with expired transfer' do
      d = create(:dossier, :en_construction, user: expediteur)
      expired_transfer = DossierTransfer.create(email: 'destinataire@example.com', dossiers: [d])
      expired_transfer.update_columns(created_at: 3.weeks.ago)
      d.update!(dossier_transfer_id: expired_transfer.id)

      expect(subject).not_to include(d)
    end
  end

  describe 'discard default devise validation when needed' do
    let(:now) { Time.zone.now }
    let(:before) { now - 1.day }
    let(:after) { now + 1.day }
    subject { user.valid? }

    shared_examples_for "validation of users.email was flacky" do
      context 'when value is username' do
        let(:email) { 'username' }
        it { is_expected.to be_falsey }
      end

      context 'when value does not contain extension' do
        let(:email) { 'username@mailserver' }
        # what we allowed but was a mistake
        it { is_expected.to be_truthy }
      end

      context 'when value include an alias' do
        let(:email) { 'username+alias@mailserver.fr' }
        it { is_expected.to be_truthy }
      end

      context 'when value includes accents' do
        let(:email) { 'tech@démarches.gouv.fr' }
        it { is_expected.to be_falsey }
      end

      context 'when value is the classic standard user@domain.ext' do
        let(:email) { 'username@mailserver.domain' }
        it { is_expected.to be_truthy }
      end
    end

    context 'when env var is not present' do
      let(:user) { build(:user, email: email) }
      before { allow(StrictEmailValidator).to receive(:strict_validation_enabled?).and_return(false).at_least(1) }
      it_behaves_like "validation of users.email was flacky"
    end

    context "record.created_at < ENV['STRICT_EMAIL_VALIDATION_STARTS_ON']" do
      let(:user) { build(:user, email: email, created_at: before) }
      before do
        allow(StrictEmailValidator).to receive(:strict_validation_enabled?).and_return(true).at_least(1)
        stub_const("StrictEmailValidator::DATE_SINCE_STRICT_EMAIL_VALIDATION", now)
      end
      it_behaves_like "validation of users.email was flacky"
    end

    context "record.created_at > ENV['STRICT_EMAIL_VALIDATION_STARTS_ON']" do
      let(:user) { build(:user, email: email, created_at: after) }
      before do
        allow(StrictEmailValidator).to receive(:strict_validation_enabled?).and_return(true).at_least(1)
        stub_const("StrictEmailValidator::DATE_SINCE_STRICT_EMAIL_VALIDATION", now)
      end
      context 'when value is username' do
        let(:email) { 'username' }
        it { is_expected.to be_falsey }
      end

      context 'when value does not contain extension' do
        let(:email) { 'username@mailserver' }
        it { is_expected.to be_falsey }
      end

      context 'when value include an alias' do
        let(:email) { 'username+alias@mailserver.fr' }
        it { is_expected.to be_truthy }
      end

      context 'when value includes accents' do
        let(:email) { 'tech@démarches.gouv.fr' }
        it { is_expected.to be_truthy }
      end

      context 'when value is the classic standard user@domain.ext' do
        let(:email) { 'username@mailserver.domain' }
        it { is_expected.to be_truthy }
      end
    end
  end

  describe '.create_or_promote_to_tiers' do
    let(:dossier) { create(:dossier) }
    let(:email) { 'beneficiaire@example.com' }

    subject(:promote) { User.create_or_promote_to_tiers(email, SecureRandom.hex, dossier) }

    context 'when no user exists for that email' do
      it 'creates a new user without marking the email as verified' do
        expect { promote }.to change { User.where(email: email).count }.from(0).to(1)

        created_user = User.find_by(email: email)
        expect(created_user.email_verified_at).to be_nil
        expect(created_user.unverified_email?).to be true
      end

      it 'does not authenticate the new user via Devise (confirmation must still happen)' do
        promote
        created_user = User.find_by(email: email)
        # The Devise confirmable contract: a freshly-created tiers account
        # must not be considered confirmed before its owner clicks the email link.
        expect(created_user.confirmed?).to be false
      end
    end

    context 'when an unverified user already exists for that email' do
      let!(:existing_user) do
        create(:user,
          email: email,
          confirmation_token: 'existing-token',
          confirmation_sent_at: 2.hours.ago,
          confirmed_at: nil)
      end

      it 'does not overwrite the active confirmation_token of the existing user' do
        expect { promote }.not_to change { existing_user.reload.confirmation_token }
      end

      it 'does not enqueue an invite_tiers email for the unverified user' do
        expect { promote }.not_to have_enqueued_mail(UserMailer, :invite_tiers)
      end
    end
  end

  describe 'session revocation' do
    let(:usager) { create(:user) }
    let(:agent) { create(:instructeur).user }

    describe '#revoke_sessions!' do
      it 'refuses to spare a session that is not persisted' do
        expect { usager.revoke_sessions!(reason: :logout_all, except: UserSession.new) }
          .to raise_error(ArgumentError, /not persisted/)
      end

      it 'refuses to spare and target at once, before anything irreversible' do
        row = usager.open_user_session!('a browser')

        expect { usager.revoke_sessions!(reason: :logout_all, except: row, only: row) }
          .to raise_error(ArgumentError, /cannot combine/)
        expect(row.reload).not_to be_unusable
      end

      it 'refuses to revoke a session that is not persisted, before breaking anything' do
        version = usager.trusted_device_version

        expect { usager.revoke_sessions!(reason: :logout_device, only: UserSession.new) }
          .to raise_error(ArgumentError, /not persisted/)

        expect(usager.reload.trusted_device_version).to eq(version)
      end

      it 'closes one device without the side effects of a total revocation' do
        one = usager.open_user_session!('a browser')
        another = usager.open_user_session!('another browser')

        expect { usager.revoke_sessions!(reason: :logout_device, only: one) }
          .not_to change { usager.reload.trusted_device_version }

        expect(one.reload.unusable_reason).to eq(:logout_device)
        expect(another.reload).not_to be_unusable
      end

      it 'closes every session, the current one included' do
        one = usager.open_user_session!('a browser')
        two = usager.open_user_session!('another browser')

        usager.update!(password: "#{users.default_password} (bis)")

        expect(one.reload).to be_unusable
        expect(two.reload).to be_unusable
      end

      # The version bump killed the cookie this row stands for: left in place, it
      # would have the renewal job warn about it, with a fresh link.
      it 'leaves the renewal job nothing to warn about' do
        instructeur = create(:instructeur)
        create(:trusted_device_token, instructeur:, activated_at: 25.days.ago)

        instructeur.user.revoke_sessions!(reason: :logout_all)

        expect(TrustedDeviceToken.expiring_in_one_week.where(instructeur:)).not_to exist
      end

      # A statement timeout on `user_sessions` is the realistic failure: without
      # one transaction the account would be half signed out and told it failed.
      it 'breaks nothing when the rows cannot be revoked' do
        instructeur = create(:instructeur)
        user = instructeur.user
        token = instructeur.trusted_device_tokens.create!
        version = user.trusted_device_version

        allow(user).to receive(:user_sessions)
          .and_raise(ActiveRecord::StatementInvalid, 'canceling statement due to statement timeout')

        # `joinable: false` makes the revocation open a savepoint of its own
        # rather than join this example's transaction, so the rollback shows.
        ActiveRecord::Base.transaction(joinable: false) do
          expect { user.revoke_sessions!(reason: :logout_all) }
            .to raise_error(ActiveRecord::StatementInvalid)
        end

        expect(user.reload.trusted_device_version).to eq(version)
        expect(TrustedDeviceToken.exists?(token.id)).to be(true)
      end
    end
  end

  describe '#session_max_lifetime' do
    it 'gives an usager the housekeeping horizon' do
      expect(create(:user).session_max_lifetime).to eq(User::USAGER_SESSION_MAX_LIFETIME)
    end

    it 'gives an administrateur a week' do
      expect(create(:administrateur).user.session_max_lifetime).to eq(1.week)
    end

    it 'gives a gestionnaire a week' do
      expect(create(:gestionnaire).user.session_max_lifetime).to eq(1.week)
    end

    # Bounded like the instructeur whose dossiers they read.
    it 'gives an expert the instructeur deadline' do
      expect(create(:expert).user.session_max_lifetime)
        .to eq(TrustedDeviceConcern::TRUSTED_DEVICE_PERIOD)
    end

    it 'gives an instructeur the trusted device period, so both expire together' do
      expect(create(:instructeur).user.session_max_lifetime)
        .to eq(TrustedDeviceConcern::TRUSTED_DEVICE_PERIOD)
    end

    it 'takes the shortest when the account holds several roles' do
      user = create(:instructeur).user
      user.create_administrateur!

      expect(user.reload.session_max_lifetime).to eq(1.week)
    end

    # A gestionnaire is the one role outside User's default eager load, so it is
    # also the one this method has to ask the database for.
    it 'counts a gestionnaire read back from the database' do
      gestionnaire = create(:gestionnaire)

      expect(User.find(gestionnaire.user_id).session_max_lifetime).to eq(1.week)
    end

    # GrantsSessionLifetimeConcern reads the lifetime with
    # `fetch(model_name.singular)`: the roles that tighten and the keys here are
    # one list, and `fetch` raises the day they diverge.
    it 'has a key for every role that tightens sessions when granted' do
      User::SESSION_MAX_LIFETIMES.each_key do |role|
        expect(role.to_s.camelize.constantize).to include(GrantsSessionLifetimeConcern)
      end
    end
  end
end
