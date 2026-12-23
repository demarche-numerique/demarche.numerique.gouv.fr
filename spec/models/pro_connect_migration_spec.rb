# frozen_string_literal: true

describe ProConnectMigration do
  let(:account) { administrateurs.default.user }
  let(:migration) { ProConnectMigration.create!(user: account, source_email: account.email) }
  let(:user_info) { { 'sub' => 'sub', 'email' => email, 'given_name' => 'Camille', 'usual_name' => 'Dupont' } }

  describe '#login_hint' do
    it 'suggests an address that looks nominative' do
      expect(ProConnectMigration.new(source_email: 'cedric.martin@exemple.gouv.fr').login_hint).to eq('cedric.martin@exemple.gouv.fr')
    end

    it 'does not suggest what looks like a functional mailbox' do
      expect(ProConnectMigration.new(source_email: 'service_rh@exemple.gouv.fr').login_hint).to be_nil
      expect(ProConnectMigration.new(source_email: 'ddt-sg@exemple.gouv.fr').login_hint).to be_nil
    end

    it 'does not suggest the address to a co-holder' do
      expect(ProConnectMigration.new(source_email: 'cedric.martin@exemple.gouv.fr', parent_id: 1).login_hint).to be_nil
    end
  end

  describe '#identify!' do
    subject { migration.identify!(auth: ProConnectService::Authentication.new(user_info:, id_token: 'id_token', amr: ['mfa'], acr: nil)) }

    context 'with the address of the account' do
      let(:email) { account.email }

      it { subject; expect(migration).to be_same_email }
    end

    context 'from another domain' do
      let(:email) { 'camille.dupont@ailleurs.fr' }

      it { subject; expect(migration).to be_domain_mismatch }
    end

    context 'with an address that already has an account' do
      let(:email) { users.usager.email }

      it { subject; expect(migration).to be_awaiting_code }
    end

    context 'with an address whose account cannot sign in' do
      let(:email) { create(:user, :unconfirmed, email: 'camille.dupont@exemple.fr').email }

      it { subject; expect(migration).to be_existing_account }
    end

    context 'with a free address of the same domain' do
      let(:email) { 'camille.dupont@exemple.fr' }

      it { subject; expect(migration).to be_awaiting_code }
    end

    context 'for a co-holder' do
      let(:origin) { ProConnectMigration.create!(user: account, source_email: account.email, state: :granted, target_user: users.usager, shared: true) }
      let(:migration) { ProConnectMigration.create!(user: account, source_email: account.email, parent: origin) }

      context 'with an address that already has an account' do
        let(:email) { users.usager.email }

        it { subject; expect(migration).to be_awaiting_code }
      end

      context 'with an address whose account cannot sign in' do
        let(:email) { create(:user, :unconfirmed, email: 'camille.dupont@exemple.fr').email }

        it { subject; expect(migration).to be_existing_account }
      end

      context 'with the old address itself' do
        let(:email) { account.email }

        it { subject; expect(migration).to be_awaiting_code }
      end

      context 'from another domain' do
        let(:email) { 'camille.dupont@ailleurs.fr' }

        it { subject; expect(migration).to be_domain_mismatch }
      end
    end
  end

  describe '#verify_code' do
    let(:email) { 'camille.dupont@exemple.fr' }
    let(:code) { '123456' }

    before do
      allow(SecureRandom).to receive(:random_number).with(1_000_000).and_return(123_456)
      migration.identify!(auth: ProConnectService::Authentication.new(user_info:, id_token: 'id_token', amr: ['mfa'], acr: nil))
      migration.send_code!(Browser.new(''))
    end

    it 'accepts the code, spaces included' do
      expect(migration.verify_code('123 456')).to be true
    end

    it 'refuses a wrong code and counts the attempt' do
      expect(migration.verify_code('000000')).to be false
      expect(migration.reload.code_attempts).to eq(1)
    end

    it 'refuses even the right code after five attempts' do
      migration.update!(code_attempts: 5)

      expect(migration.verify_code(code)).to be false
    end

    it 'refuses even the right code after ten minutes' do
      migration.update!(code_sent_at: 11.minutes.ago)

      expect(migration.verify_code(code)).to be false
    end
  end

  describe '#resend_code!' do
    let(:email) { 'camille.dupont@exemple.fr' }

    before do
      migration.identify!(auth: ProConnectService::Authentication.new(user_info:, id_token: 'id_token', amr: ['mfa'], acr: nil))
      migration.send_code!(Browser.new(''))
      migration.update_columns(code_sent_at: 2.minutes.ago)
    end

    it 'sends one code for two requests in flight' do
      in_flight = ProConnectMigration.find(migration.id)

      expect(migration.resend_code!(Browser.new(''))).to be true
      expect(in_flight.resend_code!(Browser.new(''))).to be false
    end
  end

  describe '#rename!' do
    let(:administrateur) { administrateurs.default }
    let!(:migration) do
      ProConnectMigration.create!(user: account, source_email: account.email, state: :awaiting_code, pro_connect_email: 'camille.dupont@exemple.fr')
    end
    let(:auth) { ProConnectService::Authentication.new(user_info: { 'sub' => 'sub', 'email' => 'camille.dupont@exemple.fr' }, id_token: 'id_token', amr: ['mfa'], acr: nil) }
    let(:procedure) { procedures.individual }
    let(:support_procedure) { create(:procedure, administrateur: administrateurs.blank) }
    let(:groupe) { procedure.defaut_groupe_instructeur }

    before do
      AdministrateursProcedure.create!(administrateur:, procedure: support_procedure, manager: true)
      groupe.add(instructeurs.admin)
      instructeurs.admin.assign_to.create!(groupe_instructeur: support_procedure.defaut_groupe_instructeur, manager: true)
    end

    it 'moves the account to the ProConnect address, silently, keeping its password' do
      expect { migration.rename!(auth:) }.not_to have_enqueued_mail

      account.reload
      expect(account.email).to eq('camille.dupont@exemple.fr')
      expect(account.valid_password?(users.default_password)).to be true
      expect(administrateur.reload.pro_connect_required_at).not_to be_nil
      expect(account.pro_connect_informations.pluck(:sub)).to eq(['sub'])
      expect(migration).to be_renamed
      expect(migration.shared).to be false
      expect(migration.procedure_ids).to include(procedure.id)
      expect(migration.procedure_ids).not_to include(support_procedure.id)
      expect(migration.groupe_instructeur_ids).to eq([groupe.id])
    end

    it 'drops the address change and the merge another holder left pending, and trusts the ProConnect address' do
      account.update_columns(unconfirmed_email: 'bob@exemple.fr', requested_merge_into_id: users.usager.id, email_verified_at: nil)

      migration.rename!(auth:)

      account.reload
      expect(account.unconfirmed_email).to be_nil
      expect(account.requested_merge_into).to be_nil
      expect(account.email_verified_at).not_to be_nil
    end

    it 'gives up when the account was renamed in the meantime' do
      account.update_column(:email, 'autre@exemple.fr')

      expect(migration.rename!(auth:)).to be false
    end

    it 'gives up when another migration transferred the account in the meantime' do
      ProConnectMigration.create!(user: account, source_email: account.email, state: :granted, target_user: users.usager)

      expect(migration.rename!(auth:)).to be false
      expect(account.reload.email).to eq(migration.source_email)
    end

    it 'gives up with the ProConnect identity of another address' do
      other = auth.with(user_info: { 'sub' => 'other', 'email' => 'dominique.martin@exemple.fr' })

      expect(migration.rename!(auth: other)).to be false
      expect(account.reload.email).to eq(migration.source_email)
    end
  end

  describe '#transfer!' do
    let(:administrateur) { administrateurs.default }
    let(:instructeur) { instructeurs.admin }
    let(:target) { users.usager }
    let!(:migration) do
      ProConnectMigration.create!(user: account, source_email: account.email, state: :awaiting_code, pro_connect_email: target.email)
    end
    let(:auth) { ProConnectService::Authentication.new(user_info: { 'sub' => 'sub', 'email' => target.email }, id_token: 'id_token', amr: ['mfa'], acr: nil) }
    let(:procedure) { procedures.individual }
    let(:groupe) { procedure.defaut_groupe_instructeur }
    let!(:mailbox_token) { APIToken.generate(administrateur, name: 'SI RH').first }

    before { groupe.add(instructeur) }

    it 'moves the roles of the shared account to an account without any, and leaves the shared one empty and closed' do
      expert = account.create_expert!

      expect(migration.transfer!(auth:, shared: true)).to be true

      target.reload
      expect(target).to have_attributes(administrateur:, instructeur:, expert:)
      expect(target.administrateur.procedures).to include(procedure)
      expect(target.administrateur.pro_connect_required_at).not_to be_nil
      expect(target.pro_connect_informations.pluck(:sub)).to eq(['sub'])

      mailbox = User.find(account.id)
      expect(mailbox.email).to eq(migration.source_email)
      expect(mailbox.valid_password?(users.default_password)).to be true
      expect(mailbox.administrateur.pro_connect_required_at).not_to be_nil
      expect(mailbox.administrateur.procedures.with_discarded).to be_empty
      expect(mailbox.instructeur.groupe_instructeurs).to be_empty

      expect(migration).to have_attributes(state: 'granted', target_user: target, shared: true, api_token_ids: [mailbox_token.id])
      expect(migration.procedure_ids).to include(procedure.id)
      expect(migration.groupe_instructeur_ids).to include(groupe.id)
    end

    it 'records the dossiers in progress the shared account follows, not those the first migrant follows on their own' do
      [dossiers.en_construction, dossiers.accepte].each { instructeur.follow(it) }
      target.create_instructeur!.follow(dossiers.en_instruction)

      migration.transfer!(auth:, shared: true)

      expect(migration.followed_dossier_ids).to eq([dossiers.en_construction.id])
    end

    it 'keeps the tokens of the shared account off the procedures the first migrant creates next' do
      migration.transfer!(auth:, shared: true)
      next_procedure = create(:procedure, administrateur: target.reload.administrateur)

      expect(APIToken.find(mailbox_token.id).procedure_ids).to include(procedure.id)
      expect(APIToken.find(mailbox_token.id).procedure_ids).not_to include(next_procedure.id)
    end

    it 'shortens the sessions the first migrant opened before becoming an administrateur' do
      user_session = UserSession.create!(sessionable: target, expires_at: 6.months.from_now)

      migration.transfer!(auth:, shared: true)

      expect(user_session.reload.expires_at).to be <= 1.week.from_now
    end

    it 'gives the features opened to the shared account to the first migrant too' do
      flipper = Flipper.new(Flipper::Adapters::ActiveRecord.new)
      flipper.enable_actor(:administrateur_web_hook, account)
      flipper.enable_actor(:engagement_juridique_type_de_champ, account)
      flipper.enable_actor(:engagement_juridique_type_de_champ, target)

      migration.transfer!(auth:, shared: true)

      expect(flipper.enabled?(:administrateur_web_hook, target)).to be true
      expect(flipper.enabled?(:administrateur_web_hook, account)).to be true
    end

    it 'drops the address change and the merges left pending on the shared account, in both directions' do
      account.update_columns(unconfirmed_email: 'bob@exemple.fr', requested_merge_into_id: users.instructeur.id)
      target.update_columns(requested_merge_into_id: account.id)

      migration.transfer!(auth:, shared: false)

      expect(account.reload).to have_attributes(unconfirmed_email: nil, requested_merge_into_id: nil)
      expect(target.reload.requested_merge_into_id).to be_nil
    end

    context 'to an administrateur' do
      let(:target) { administrateurs.blank.user }
      let!(:own_token) { APIToken.generate(target.administrateur).first }

      it 'pins the tokens of each one on its own procedures' do
        own_procedure = create(:procedure, administrateur: target.administrateur)

        migration.transfer!(auth:, shared: true)

        expect(own_token.reload.allowed_procedure_ids).to eq([own_procedure.id])
        expect(mailbox_token.reload.administrateur).to eq(target.administrateur)
        expect(mailbox_token.allowed_procedure_ids).to include(procedure.id)
        expect(mailbox_token.allowed_procedure_ids).not_to include(own_procedure.id)
        expect(target.administrateur.reload.procedures).to include(procedure, own_procedure)
      end

      it 'cancels the handover of a token proposed to the shared account' do
        own_token.update!(transfer_recipient: administrateur)

        migration.transfer!(auth:, shared: true)

        expect(own_token.reload.transfer_recipient).to be_nil
      end

      it 'leaves its tokens as they were when it already administers every procedure of the shared account' do
        administrateur.procedures.with_discarded.each { AdministrateursProcedure.create!(administrateur: target.administrateur, procedure: it) }

        migration.transfer!(auth:, shared: true)

        expect(own_token.reload.allowed_procedure_ids).to be_nil
      end
    end

    context 'to an instructeur of a groupe of the shared account' do
      let(:target) { users.instructeur }
      let(:own_instructeur) { instructeurs.default }
      let(:mailbox_view) { instructeur.assign_to.find_by!(groupe_instructeur: groupe).procedure_presentation_or_default_and_errors.first }

      before do
        groupe.add(own_instructeur)
        procedure.update!(admin_default_procedure_presentation_id: mailbox_view.id, admin_default_procedure_presentation_active: true)
      end

      it 'leaves nothing on the shared account' do
        dossier = dossiers.en_construction
        [instructeur, own_instructeur].each do |follower|
          follower.follow(dossier)
          DossierNotification.create_or_find_by!(dossier:, instructeur: follower, notification_type: :message)
          InstructeursProcedure.create_or_find_by!(instructeur: follower, procedure:, position: 0)
        end

        migration.transfer!(auth:, shared: true)

        expect(groupe.reload.instructeurs).to include(own_instructeur)
        expect(groupe.instructeurs).not_to include(instructeur)
        expect(Follow.where(instructeur:)).to be_empty
        expect(DossierNotification.where(instructeur:)).to be_empty
        expect(InstructeursProcedure.where(instructeur:)).to be_empty
      end

      it 'keeps the view the shared account shows by default to the instructeurs of the procedure' do
        migration.transfer!(auth:, shared: true)

        expect(mailbox_view.reload.instructeur).to eq(own_instructeur)
        expect(procedure.reload.admin_default_procedure_presentation_active).to be true
      end

      it 'keeps the own view of the first migrant instead, and the procedure has no default one any more' do
        own_view = own_instructeur.assign_to.find_by!(groupe_instructeur: groupe).procedure_presentation_or_default_and_errors.first

        migration.transfer!(auth:, shared: true)

        expect(own_view.reload.instructeur).to eq(own_instructeur)
        expect(ProcedurePresentation.exists?(mailbox_view.id)).to be false
        expect(procedure.reload.admin_default_procedure_presentation_active).to be false
      end

      it 'turns on the email alerts of the shared account, and leaves the other settings of the first migrant' do
        InstructeursProcedure.find_or_initialize_by(instructeur:, procedure:).update!(position: 0, instant_email_new_message: true, display_message_notifications: 'all')
        own_settings = InstructeursProcedure.find_or_initialize_by(instructeur: own_instructeur, procedure:)
        own_settings.update!(position: 0, daily_email_summary: true)

        migration.transfer!(auth:, shared: true)

        expect(own_settings.reload).to have_attributes(instant_email_new_message: true, daily_email_summary: true, display_message_notifications: 'followed')
      end
    end

    it 'gives up when the shared account was renamed in the meantime' do
      account.update_column(:email, 'autre@exemple.fr')

      expect(migration.transfer!(auth:, shared: true)).to be false
      expect(target.reload.administrateur).to be_nil
    end

    it 'gives up when another migration transferred the shared account in the meantime' do
      ProConnectMigration.create!(user: account, source_email: account.email, state: :granted, target_user: users.instructeur)

      expect(migration.transfer!(auth:, shared: true)).to be false
      expect(target.reload.administrateur).to be_nil
    end

    it 'gives up when the existing account can no longer sign in' do
      target.update_column(:blocked_at, Time.current)

      expect(migration.transfer!(auth:, shared: true)).to be false
      expect(target.reload.administrateur).to be_nil
    end
  end

  describe '#grant!' do
    let(:auth) { ProConnectService::Authentication.new(user_info: { 'sub' => 'sub2', 'email' => email }, id_token: 'id_token', amr: ['mfa'], acr: nil) }
    let(:procedure) { procedures.individual }
    let(:discarded_procedure) { create(:procedure, administrateur: administrateurs.blank, hidden_at: Time.current) }
    let(:groupe) { procedure.defaut_groupe_instructeur }
    let(:other_groupe) { create(:groupe_instructeur, procedure:) }
    let(:origin) do
      ProConnectMigration.create!(
        user: account, source_email: account.email, state: :granted, shared: true,
        procedure_ids: [procedure.id, discarded_procedure.id], groupe_instructeur_ids: [groupe.id, other_groupe.id]
      )
    end
    let(:migration) do
      ProConnectMigration.create!(
        user: account, source_email: account.email, parent: origin, state: :awaiting_code,
        pro_connect_email: email
      )
    end

    context 'with a new address' do
      let(:email) { 'dominique.martin@exemple.fr' }

      it 'creates an administrateur of the recorded procedures, trashed ones included, and an instructeur of the recorded groups' do
        migration.grant!(auth:)

        target = User.find_by!(email:)
        expect(target.administrateur.procedures.with_discarded).to contain_exactly(procedure, discarded_procedure)
        expect(target.administrateur.pro_connect_required_at).not_to be_nil
        expect(target.instructeur.groupe_instructeurs).to contain_exactly(groupe, other_groupe)
        expect(target.pro_connect_informations.pluck(:sub)).to eq(['sub2'])
        expect(migration).to have_attributes(state: 'granted', target_user: target)
      end
    end

    context 'with the address of an administrateur who has api tokens' do
      let(:administrateur) { administrateurs.blank }
      let(:email) { administrateur.email }
      let!(:own_procedure) { procedures.brouillon.tap { AdministrateursProcedure.create!(administrateur:, procedure: it) } }
      let!(:support_procedure) { procedures.close.tap { AdministrateursProcedure.create!(administrateur:, procedure: it, manager: true) } }
      let!(:full_access) { APIToken.generate(administrateur).first }
      let!(:expired) { APIToken.generate(administrateur).first.tap { it.update_column(:expires_at, 1.day.ago) } }

      it 'pins the valid full access ones on its own procedures before granting the others' do
        migration.grant!(auth:)

        expect(full_access.reload).to have_attributes(allowed_procedure_ids: contain_exactly(own_procedure.id, discarded_procedure.id, support_procedure.id), follows_clones: true)
        expect(expired.reload.allowed_procedure_ids).to be_nil
        expect(administrateur.reload.procedures).to include(procedure)
      end

      it 'leaves them as they were when it already administers every recorded procedure' do
        AdministrateursProcedure.create!(administrateur:, procedure:)

        expect(migration.grant!(auth:)).to be true
        expect(full_access.reload.allowed_procedure_ids).to be_nil
      end
    end

    context 'with the address of the first migrant' do
      let(:email) { administrateurs.blank.email }

      it 'gives up, leaving their api tokens as they were' do
        origin.update!(target_user: administrateurs.blank.user)
        token = APIToken.generate(administrateurs.blank).first

        expect(migration.grant!(auth:)).to be false
        expect(token.reload.allowed_procedure_ids).to be_nil
      end
    end

    context 'with the address of a co-holder who already migrated' do
      let(:email) { users.usager.email }

      it 'gives up' do
        ProConnectMigration.create!(user: account, source_email: account.email, parent: origin, state: :granted, target_user: users.usager)

        expect(migration.grant!(auth:)).to be false
        expect(users.usager.reload.administrateur).to be_nil
      end
    end

    context 'with an account that can no longer sign in' do
      let(:email) { users.usager.email }

      it 'gives up' do
        users.usager.update_column(:blocked_at, Time.current)

        expect(migration.grant!(auth:)).to be false
        expect(users.usager.reload.administrateur).to be_nil
      end
    end

    context 'with the ProConnect identity of another address' do
      let(:email) { 'dominique.martin@exemple.fr' }

      it 'gives up' do
        other = auth.with(user_info: { 'sub' => 'other', 'email' => 'claude.durand@exemple.fr' })

        expect(migration.grant!(auth: other)).to be false
        expect(User.exists?(email: email)).to be false
      end
    end

    context 'with an address that already has an account' do
      let(:email) { users.usager.email }

      it 'completes it' do
        migration.grant!(auth:)

        expect(users.usager.reload.administrateur.procedures.with_discarded).to contain_exactly(procedure, discarded_procedure)
      end
    end

    context 'with the address of an administrateur not tied to ProConnect yet' do
      let(:administrateur) { administrateurs.blank }
      let(:email) { administrateur.email }

      it 'ties it to ProConnect for good' do
        administrateur.update!(pro_connect_required_at: nil)

        migration.grant!(auth:)

        expect(administrateur.reload.pro_connect_required_at).not_to be_nil
      end
    end

    context 'with the address of an instructeur' do
      let(:instructeur) { instructeurs.default }
      let(:email) { instructeur.email }

      it 'merges the recorded groups with its own' do
        own_groupes = instructeur.groupe_instructeurs.to_a

        migration.grant!(auth:)

        expect(instructeur.reload.groupe_instructeurs).to match_array((own_groupes + [groupe, other_groupe]).uniq)
      end
    end

    context 'when the first migrant is an instructeur' do
      let(:email) { users.usager.email }
      let!(:co_holder) { users.usager.create_instructeur! }
      let(:first_migrant) { create(:instructeur) }

      before { origin.update!(target_user: first_migrant.user) }

      it 'gives the co-holder the settings of the first migrant on the procedure, notifications included, ahead of their own procedures' do
        InstructeursProcedure.create!(instructeur: first_migrant, procedure:, position: 0, instant_email_new_message: true, display_dossier_depose_notifications: 'none')
        InstructeursProcedure.create!(instructeur: co_holder, procedure: procedures.brouillon, position: 3)
        unfollowed = create(:dossier, :en_construction, procedure:)

        migration.grant!(auth:)

        expect(co_holder.instructeurs_procedures.find_by!(procedure:)).to have_attributes(position: 4, instant_email_new_message: true)
        expect(co_holder.dossier_notifications.where(dossier: unfollowed)).to be_empty
      end

      it 'leaves alone those the co-holder has' do
        InstructeursProcedure.create!(instructeur: first_migrant, procedure:, position: 1, instant_email_new_message: true)
        own_settings = InstructeursProcedure.create!(instructeur: co_holder, procedure:, position: 1)

        migration.grant!(auth:)

        expect(co_holder.instructeurs_procedures).to contain_exactly(own_settings)
        expect(own_settings.reload.instant_email_new_message).to be false
      end

      it 'gives the co-holder the features opened to the shared account' do
        flipper = Flipper.new(Flipper::Adapters::ActiveRecord.new)
        flipper.enable_actor(:administrateur_web_hook, account)

        migration.grant!(auth:)

        expect(flipper.enabled?(:administrateur_web_hook, co_holder.user)).to be true
      end

      context 'who follows dossiers of the shared account' do
        let(:dossier) { dossiers.en_construction }

        before do
          origin.update!(followed_dossier_ids: [dossier.id])
          [dossier, dossiers.en_instruction].each { first_migrant.follow(it) }
          Follow.insert_all([first_migrant.follows.find_by(dossier:).attributes.except('id')])
          first_migrant.follows.where(dossier:).update_all(messagerie_seen_at: Time.zone.local(2026, 12, 1))
        end

        it 'makes the co-holder follow the recorded ones, read up to where the first migrant did' do
          expect { migration.grant!(auth:) }.not_to change { dossier.reload.updated_at }

          expect(co_holder.follows).to contain_exactly(have_attributes(dossier:, messagerie_seen_at: Time.zone.local(2026, 12, 1)))
          expect(co_holder.dossier_notifications).to contain_exactly(have_attributes(dossier:, notification_type: 'message'))
        end

        it 'leaves out the notifications the co-holder turned off' do
          InstructeursProcedure.create!(instructeur: co_holder, procedure: dossier.procedure, position: 1, display_message_notifications: 'none')

          migration.grant!(auth:)

          expect(co_holder.follows).to contain_exactly(have_attributes(dossier:))
          expect(co_holder.dossier_notifications.where(dossier:)).to be_empty
        end

        it 'leaves alone the one the co-holder already follows' do
          co_holder.follow(dossier)

          expect { migration.grant!(auth:) }.not_to change { [co_holder.follows.reload.to_a, co_holder.dossier_notifications.reload.to_a] }
        end

        it 'leaves out the one that moved to a groupe the co-holder is not in' do
          dossier.update_column(:groupe_instructeur_id, create(:groupe_instructeur, procedure:).id)

          migration.grant!(auth:)

          expect(co_holder.follows).to be_empty
        end
      end
    end
  end
end
