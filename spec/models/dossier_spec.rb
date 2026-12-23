# frozen_string_literal: true

describe Dossier, type: :model do
  before_all { seed "cases/sva" }

  let(:user) { users.usager }

  describe 'has_many preloaded_commentaires' do
    let(:dossier) { dossiers.en_instruction }
    let!(:commentaire) { create :commentaire, created_at: '2016-03-14', dossier: }
    let!(:commentaire_2) { create :commentaire, created_at: '2016-03-15', dossier: }
    let!(:commentaire_3) { create :commentaire, created_at: '2016-03-16', dossier: }

    it 'returns commentaires in desc order' do
      expect(dossier.preloaded_commentaires).to eq([commentaire_3, commentaire_2, commentaire])
    end

    context 'with attachments' do
      before { create_list(:commentaire, 2, :with_file, dossier:) }

      it 'preloads what BlobProcessorConcern reads on each attachment' do
        blobs = Dossier.find(dossier.id).preloaded_commentaires.flat_map { it.piece_jointe.map(&:blob) }

        queries = []
        ActiveSupport::Notifications.subscribed(-> (*, payload) { queries << payload[:sql] }, 'sql.active_record') do
          blobs.each { [it.representation_required?, it.watermark_pending?] }
        end

        expect(blobs.size).to eq(2)
        expect(queries).to eq([])
      end
    end
  end

  describe 'scopes' do
    describe '.default_scope' do
      empty_seeds Dossier

      let!(:dossier) { create(:dossier, procedure: procedures.individual) }

      subject { Dossier.all }

      it { is_expected.to match_array([dossier]) }
    end

    describe '.without_followers' do
      empty_seeds Dossier

      let!(:dossier_with_follower) { create(:dossier, :followed, :with_entreprise, user:, procedure: procedures.entreprise) }
      let!(:dossier_without_follower) { create(:dossier, :with_entreprise, user:, procedure: procedures.entreprise) }

      it { expect(Dossier.without_followers.to_a).to eq([dossier_without_follower]) }
    end

    describe 'brouillons_recently_updated' do
      empty_seeds Dossier

      let!(:dossier_en_brouillon) { create(:dossier, procedure: procedures.individual) }
      let!(:dossier_en_brouillon_2) { create(:dossier, procedure: procedures.individual) }

      it { expect(Dossier.brouillons_recently_updated).to eq([dossier_en_brouillon_2, dossier_en_brouillon]) }
    end

    describe 'by_statut' do
      let_it_be(:procedure) { procedures.brouillon }
      let_it_be(:dossier_en_construction) { create(:dossier, :en_construction, procedure:) }
      let_it_be(:dossier_en_instruction) { create(:dossier, :en_instruction, procedure:) }
      let_it_be(:dossier_accepte) { create(:dossier, :accepte, procedure:) }
      let_it_be(:dossier_refuse) { create(:dossier, :refuse, procedure:) }
      let_it_be(:dossier_accepte_archive) { create(:dossier, :accepte, :archived, procedure:) }
      let_it_be(:dossier_accepte_deleted) { create(:dossier, :accepte, :hidden_by_administration, procedure:) }
      let_it_be(:dossier_accepte_archive_deleted) { create(:dossier, :accepte, :archived, :hidden_by_administration, procedure:) }

      let(:dossiers) { [dossier_en_construction, dossier_en_instruction, dossier_accepte, dossier_refuse] }

      context 'tous' do
        it do
          expect(procedure.dossiers.by_statut('tous')).to match_array(dossiers - [dossier_accepte_archive, dossier_accepte_archive_deleted])
        end
      end

      context 'a-suivre' do
        it do
          expect(procedure.dossiers.by_statut('a-suivre')).to match_array([dossier_en_construction, dossier_en_instruction])
        end
      end

      context 'supprimes' do
        it do
          expect(procedure.dossiers.by_statut('supprimes')).to match_array([dossier_accepte_deleted, dossier_accepte_archive_deleted])
        end
      end

      context 'archives' do
        it do
          expect(procedure.dossiers.by_statut('archives')).to match_array([dossier_accepte_archive])
        end
      end
    end

    describe '.instruction_action?' do
      it 'is true when its an instruction action' do
        expect(described_class.instruction_action?('accepter')).to be(true)
        expect(described_class.instruction_action?('refuser')).to be(true)
        expect(described_class.instruction_action?('classer_sans_suite')).to be(true)
        expect(described_class.instruction_action?('passer_en_instruction')).to be(false)
        expect(described_class.instruction_action?(nil)).to be(false)
      end
    end

    describe '.brouillon_expired_after_notice_grace' do
      empty_seeds Dossier

      let(:interval_between_first_and_second_expiration) { Dossier::MONTHS_AFTER_EXPIRATION.months + Dossier::DAYS_AFTER_EXPIRATION.days }

      let!(:dossier_brouillon_expired_and_noticed_long_time_ago) do
        travel_to(5.months.ago) do
          create(:dossier,
            state: :brouillon,
            procedure: procedures.individual,
            brouillon_close_to_expiration_notice_sent_at: 1.day.ago)
        end
      end

      let!(:dossier_brouillon_not_expired) do
        travel_to(1.month.ago) do
          create(:dossier,
            state: :brouillon,
            procedure: procedures.individual)
        end
      end

      let!(:dossier_brouillon_expired_but_noticed_recently) do
        travel_to(5.months.ago) do
          create(:dossier,
            state: :brouillon,
            procedure: procedures.individual,
            brouillon_close_to_expiration_notice_sent_at: (4.months + 20.days).from_now)
        end
      end

      let!(:dossier_brouillon_expired_but_not_noticed_yet) do
        travel_to(5.months.ago) do
          create(:dossier,
            state: :brouillon,
            procedure: procedures.individual)
        end
      end

      let!(:dossier_instruction_expired) do
        travel_to(5.months.ago) do
          create(:dossier,
            state: :en_instruction,
            procedure: procedures.individual,
            brouillon_close_to_expiration_notice_sent_at: 1.day.ago)
        end
      end

      let!(:dossier_hidden) do
        travel_to(5.months.ago) do
          create(:dossier,
            state: :brouillon,
            procedure: procedures.individual,
            brouillon_close_to_expiration_notice_sent_at: 1.day.ago,
            hidden_by_user_at: Time.zone.now)
        end
      end

      it 'returns only visible brouillon dossiers whose expiration notice period has passed' do
        expect(Dossier.brouillon_expired_after_notice_grace).to contain_exactly(dossier_brouillon_expired_and_noticed_long_time_ago)
      end
    end

    describe '.brouillon_expired_without_notice' do
      empty_seeds Dossier

      let(:published_procedure) { procedures.individual }
      let(:closed_procedure) { procedures.close }
      let(:draft_procedure)  { procedures.brouillon }

      # targets: expired + structurally never notified
      let!(:expired_on_closed) { create(:dossier, procedure: closed_procedure).tap { |d| d.update_column(:expired_at, 1.day.ago) } }
      let!(:expired_on_draft)  { create(:dossier, procedure: draft_procedure).tap { |d| d.update_column(:expired_at, 1.day.ago) } }
      let!(:expired_preview)   { create(:dossier, procedure: published_procedure, for_procedure_preview: true).tap { |d| d.update_column(:expired_at, 1.day.ago) } }

      # non-targets
      let!(:expired_on_published)  { create(:dossier, procedure: published_procedure).tap { |d| d.update_column(:expired_at, 1.day.ago) } }
      let!(:not_expired_on_closed) { create(:dossier, procedure: closed_procedure).tap { |d| d.update_column(:expired_at, 1.day.from_now) } }
      let!(:hidden_on_closed)      { create(:dossier, :hidden_by_user, procedure: closed_procedure).tap { |d| d.update_column(:expired_at, 1.day.ago) } }
      # proves state_brouillon gate
      let!(:en_construction_on_closed) { create(:dossier, :en_construction, procedure: closed_procedure).tap { |d| d.update_column(:expired_at, 1.day.ago) } }

      it 'returns only expired brouillons structurally outside the notice path' do
        expect(Dossier.brouillon_expired_without_notice)
          .to contain_exactly(expired_on_closed, expired_on_draft, expired_preview)
      end
    end
  end

  describe 'validations' do
    let(:procedure) { procedures.individual }
    subject(:dossier) { dossiers.brouillon }

    it 'validates presence of required attributes' do
      is_expected.to validate_presence_of(:individual)
      is_expected.to validate_presence_of(:user)
    end

    describe 'mandataire identity' do
      let(:procedure) { create(:procedure, :for_individual) }

      context 'for_tiers brouillon without mandataire names (transient persona choice)' do
        let(:dossier) { create(:dossier, :with_individual, procedure:) }
        before { dossier.update_columns(for_tiers: true) }

        it { expect(dossier.reload).to be_valid }
      end

      context 'for_tiers en_construction without mandataire names (RAILS-M9G)' do
        let(:dossier) { create(:dossier, :en_construction, :with_individual, procedure:) }
        before { dossier.update_columns(for_tiers: true) }

        it 'is invalid: deposit and later states require the mandataire identity' do
          dossier.reload
          expect(dossier).not_to be_valid
          expect(dossier.errors.map(&:attribute)).to include(:mandataire_first_name, :mandataire_last_name)
        end
      end
    end

    context 'when dossier has deleted_user_email_never_send' do
      subject(:dossier) { create(:dossier, procedure: procedure, deleted_user_email_never_send: "seb@totoro.org") }

      it { is_expected.not_to validate_presence_of(:user) }
    end

    context 'when dossier is prefilled' do
      subject(:dossier) { create(:dossier, procedure: procedure, prefilled: true) }

      it { is_expected.not_to validate_presence_of(:user) }
    end
  end

  describe 'brouillon_close_to_expiration' do
    let_it_be(:procedure) { create(:procedure, :published, duree_conservation_dossiers_dans_ds: 6) }
    let_it_be(:young_dossier) { create(:dossier, :en_construction, procedure:) }
    let_it_be(:expiring_dossier) { create(:dossier, updated_at: 85.days.ago, procedure:) }
    let_it_be(:expiring_dossier_with_notification) { create(:dossier, updated_at: 85.days.ago, brouillon_close_to_expiration_notice_sent_at: Time.zone.now, procedure:) }
    let_it_be(:just_expired_dossier) { create(:dossier, updated_at: (6.months + 1.hour + 10.seconds).ago, procedure:) }
    let_it_be(:long_expired_dossier) { create(:dossier, updated_at: 1.year.ago, procedure:) }

    subject { Dossier.brouillon_close_to_expiration }

    it do
      is_expected.not_to include(young_dossier)
      is_expected.to include(expiring_dossier)
      is_expected.to include(just_expired_dossier)
      is_expected.to include(long_expired_dossier)

      expect(expiring_dossier.close_to_expiration?).to be_truthy
      expect(expiring_dossier_with_notification.close_to_expiration?).to be_truthy
    end

    context 'does not include an expiring dossier that has been postponed' do
      before do
        expiring_dossier.extend_conservation(1.month)
        expiring_dossier_with_notification.extend_conservation(1.month)
        expiring_dossier.reload
        expiring_dossier_with_notification.reload
      end

      it do
        is_expected.not_to include(expiring_dossier)

        expect(expiring_dossier.close_to_expiration?).to be_falsey
        expect(expiring_dossier_with_notification.close_to_expiration?).to be_falsey

        expect(expiring_dossier.expiration_date).to eq(expiring_dossier.expiration_date_with_extension)
        expect(expiring_dossier_with_notification.expiration_date).to eq(expiring_dossier_with_notification.expiration_date_with_extension)
      end
    end

    context 'when .close_to_expiration' do
      subject { Dossier.close_to_expiration }
      it do
        is_expected.not_to include(young_dossier)
        is_expected.to include(expiring_dossier)
        is_expected.to include(just_expired_dossier)
        is_expected.to include(long_expired_dossier)
      end
    end
  end

  describe '#editable_draft?' do
    it 'is true for a brouillon on an open procedure' do
      expect(dossiers.brouillon.editable_draft?).to be(true)
    end

    it 'is false once submitted' do
      expect(dossiers.en_construction.editable_draft?).to be(false)
    end

    it 'is false for a brouillon on a closed procedure' do
      dossier = create(:dossier, :brouillon, procedure: procedures.close)

      expect(dossier.editable_draft?).to be(false)
    end
  end

  describe '#nb_days_before_expiration' do
    let(:dossier) { dossiers.brouillon }

    it 'counts the number of days until expired_at' do
      dossier.update_column(:expired_at, 5.days.from_now.change(hour: 23))
      expect(dossier.nb_days_before_expiration).to eq(5)
    end
  end

  describe '#close_to_expiration?' do
    context 'when expired_at is nil' do
      let(:dossier) { dossiers.brouillon }

      before { dossier.update_column(:expired_at, nil) }

      it { expect(dossier.close_to_expiration?).to be(false) }
    end
  end

  describe '#instructeur_can_extend_conservation?' do
    subject { dossier.instructeur_can_extend_conservation? }

    before { dossier.update_column(:expired_at, expired_at) }

    context 'when the dossier is termine and close to expiration' do
      let(:dossier) { dossiers.accepte }
      let(:expired_at) { 1.week.from_now }

      it { is_expected.to be(true) }
    end

    context 'when the dossier is termine but not close to expiration yet' do
      let(:dossier) { dossiers.accepte }
      let(:expired_at) { 6.months.from_now }

      it { is_expected.to be(false) }
    end

    context 'when the dossier is a brouillon close to expiration' do
      let(:dossier) { dossiers.brouillon }
      let(:expired_at) { 1.week.from_now }

      it { is_expected.to be(false) }
    end

    context 'when the dossier is en instruction' do
      let(:dossier) { dossiers.en_instruction }
      let(:expired_at) { 1.week.from_now }

      it { is_expected.to be(false) }
    end
  end

  describe "en_construction never expires (#13178)" do
    # backdated so that it would be close to expiration if en_construction dossiers could expire
    let(:dossier) { dossiers.en_construction.tap { it.update_columns(en_construction_at: 85.days.ago) } }

    it "is not expirable" do
      expect(dossier.expirable?).to be(false)
    end

    it "is never close_to_expiration" do
      dossier.update_column(:expired_at, 3.days.from_now)
      expect(dossier.close_to_expiration?).to be(false)
    end

    it "has no expiration_date" do
      expect(dossier.expiration_date).to be_nil
    end

    it "has not expired" do
      expect(dossier.has_expired?).to be(false)
    end

    it "cannot extend conservation" do
      expect(dossier.usager_can_extend_conservation?).to be(false)
    end
  end

  describe 'termine_close_to_expiration' do
    let_it_be(:procedure) { create(:procedure, :published, duree_conservation_dossiers_dans_ds: 6) }
    let_it_be(:young_dossier) { create(:dossier, state: :accepte, procedure:, processed_at: 2.days.ago) }
    let_it_be(:expiring_dossier) { create(:dossier, state: :accepte, procedure:, processed_at: 175.days.ago) }
    let_it_be(:expiring_dossier_with_notification) { create(:dossier, state: :accepte, procedure:, processed_at: 175.days.ago, termine_close_to_expiration_notice_sent_at: Time.zone.now) }
    let_it_be(:just_expired_dossier) { create(:dossier, state: :accepte, procedure:, processed_at: (6.months + 1.hour + 10.seconds).ago) }
    let_it_be(:long_expired_dossier) { create(:dossier, state: :accepte, procedure:, processed_at: 1.year.ago) }

    subject { Dossier.termine_close_to_expiration }

    before { procedure.dossiers.each(&:update_expired_at) }

    it do
      is_expected.not_to include(young_dossier)
      is_expected.to include(expiring_dossier)
      is_expected.to include(just_expired_dossier)
      is_expected.to include(long_expired_dossier)

      expect(expiring_dossier.reload.close_to_expiration?).to be_truthy
      expect(expiring_dossier_with_notification.reload.close_to_expiration?).to be_truthy
    end

    context 'does not include an expiring dossier that has been postponed' do
      before do
        expiring_dossier.extend_conservation(1.month)
        expiring_dossier_with_notification.extend_conservation(1.month)
        expiring_dossier.reload
        expiring_dossier_with_notification.reload
      end

      it do
        is_expected.not_to include(expiring_dossier)

        expect(expiring_dossier.close_to_expiration?).to be_falsey
        expect(expiring_dossier_with_notification.close_to_expiration?).to be_falsey

        expect(expiring_dossier.expiration_date).to eq(expiring_dossier.expiration_date_with_extension)
        expect(expiring_dossier_with_notification.expiration_date).to eq(expiring_dossier_with_notification.expiration_date_with_extension)
      end
    end

    context 'when .close_to_expiration' do
      subject { Dossier.close_to_expiration }
      it do
        is_expected.not_to include(young_dossier)
        is_expected.to include(expiring_dossier)
        is_expected.to include(just_expired_dossier)
        is_expected.to include(long_expired_dossier)
      end
    end
  end

  describe "#extend_conservation" do
    subject { dossier.extend_conservation(1.month) }

    let(:dossier) { dossiers.en_construction }

    context "when the dossier has a dossier_expirant notification" do
      let!(:notification_expirant) { create(:dossier_notification, dossier:, notification_type: :dossier_expirant) }

      it "destroys dossier_expirant notification" do
        subject
        expect(DossierNotification.where(dossier:).count).to eq(0)
      end
    end
  end

  describe "#restore" do
    subject { dossier.restore(author) }

    let(:dossier) { dossiers.en_construction.tap { it.update_columns(hidden_by_administration_at: 1.hour.ago) } }

    context "when an instructeur restore the dossier" do
      let(:author) { instructeurs.default }

      context "when there is a dossier_suppression notification" do
        let!(:notification_suppression) { create(:dossier_notification, dossier:, notification_type: :dossier_suppression) }

        it "destroys the notification" do
          subject
          expect(DossierNotification.where(dossier:).count).to eq(0)
        end
      end
    end

    context "when the usager restores a dossier hidden before the automatic closing" do
      let(:dossier) { dossiers.en_construction.tap { it.update_columns(hidden_by_user_at: 1.hour.ago, hidden_by_reason: :user_request) } }
      let(:author) { dossier.user }
      let(:auto_archive_on) { 1.day.ago.to_date }

      before { dossier.procedure.update_columns(auto_archive_on:) }

      it "passes it en instruction" do
        subject
        expect(dossier.reload).to be_en_instruction
        expect(dossier).not_to be_hidden_by_user
      end

      context "when the closing date is in the future" do
        let(:auto_archive_on) { 1.day.from_now.to_date }

        it { expect { subject }.not_to change { dossier.reload.state } }
      end
    end
  end

  describe 'methods' do
    describe '#build_default_values' do
      let(:dossier) { build(:dossier, procedure: procedure, user: user) }

      subject do
        dossier.individual = nil
        dossier.build_default_values
      end

      context 'when the dossier belongs to a procedure for individuals' do
        let(:procedure) { procedures.individual }

        it 'creates a default individual' do
          subject
          expect(dossier.individual).to be_present
          expect(dossier.individual.nom).to be_nil
          expect(dossier.individual.prenom).to be_nil
          expect(dossier.individual.gender).to be_nil
        end

        context 'and the user signs-in using FranceConnect' do
          let(:user) { create(:user, france_connect_informations: [build(:france_connect_information)]) }

          it 'fills the individual with the informations from FranceConnect' do
            subject
            expect(dossier.individual.nom).to eq('DUBOIS')
            expect(dossier.individual.prenom).to eq('Angela Claire Louise')
            expect(dossier.individual.gender).to eq(Individual::GENDER_FEMALE)
          end
        end
        context 'and the user signs-in using FranceConnect many times' do
          let(:user) { create(:user, france_connect_informations: [build(:france_connect_information), build(:france_connect_information)]) }

          it 'fills the individual with the informations from FranceConnect' do
            subject
            expect(dossier.individual.nom).to eq(nil)
            expect(dossier.individual.prenom).to eq(nil)
            expect(dossier.individual.gender).to eq(nil)
          end
        end
      end

      context 'when the dossier belongs to a procedure for moral personas' do
        let(:procedure) { procedures.entreprise }

        it 'doesn’t create a individual' do
          subject
          expect(dossier.individual).to be_nil
        end
      end
    end

    describe '#update_for_tiers' do
      let(:individual) { build(:individual, nom: 'Dupont', prenom: 'Jean', gender: Individual::GENDER_MALE, birthdate: Date.new(1980, 1, 1)) }
      let(:dossier) { create(:dossier, procedure: procedures.individual, user:, individual:) }

      context 'when user is connected via FranceConnect with one identity' do
        let(:user) { create(:user, france_connect_informations: [build(:france_connect_information)]) }

        context 'switching to for_tiers' do
          it 'prefills mandataire and resets individual' do
            dossier.assign_for_tiers(true)

            expect(dossier.for_tiers).to be true
            expect(dossier.mandataire_first_name).to eq('Angela Claire Louise')
            expect(dossier.mandataire_last_name).to eq('DUBOIS')
            expect(dossier.individual.nom).to be_nil
            expect(dossier.individual.prenom).to be_nil
          end
        end

        context 'switching from for_tiers to for self' do
          before { dossier.update_columns(for_tiers: true) }

          it 'prefills individual from FranceConnect' do
            dossier.individual.update_columns(nom: nil, prenom: nil, gender: nil)
            dossier.assign_for_tiers(false)

            expect(dossier.for_tiers).to be false
            expect(dossier.individual.nom).to eq('DUBOIS')
            expect(dossier.individual.prenom).to eq('Angela Claire Louise')
            expect(dossier.individual.gender).to eq(Individual::GENDER_FEMALE)
          end
        end
      end

      context 'when the session is connected via ProConnect' do
        let(:user) { create(:user, :with_pci) }
        let(:identity_source) { IdentityPrefillSource.new(dossier:, source: :pro_connect) }

        context 'switching to for_tiers' do
          it 'prefills mandataire from ProConnect and resets individual' do
            dossier.assign_for_tiers(true, identity_source:)

            expect(dossier.for_tiers).to be true
            expect(dossier.mandataire_first_name).to eq('John')
            expect(dossier.mandataire_last_name).to eq('Doe')
            expect(dossier.individual.nom).to be_nil
            expect(dossier.individual.prenom).to be_nil
          end
        end

        context 'switching from for_tiers to for self' do
          before { dossier.update_columns(for_tiers: true) }

          it 'prefills individual nom/prenom from ProConnect, leaves gender untouched' do
            dossier.individual.update_columns(nom: nil, prenom: nil, gender: nil)
            dossier.assign_for_tiers(false, identity_source:)

            expect(dossier.for_tiers).to be false
            expect(dossier.individual.nom).to eq('Doe')
            expect(dossier.individual.prenom).to eq('John')
            expect(dossier.individual.gender).to be_nil
          end
        end

        it 'without a ProConnected session, keeps individual and clears mandataire' do
          dossier.assign_for_tiers(true)

          expect(dossier.mandataire_first_name).to be_nil
          expect(dossier.individual.nom).to eq('Dupont')
        end
      end

      context 'when user is not connected via FranceConnect' do
        let(:user) { users.usager }

        it 'keep individual, clear mandataire' do
          dossier.assign_for_tiers(true)

          expect(dossier.for_tiers).to be true
          expect(dossier.mandataire_first_name).to be_nil
          expect(dossier.mandataire_last_name).to be_nil
          expect(dossier.individual.nom).to eq('Dupont')
          expect(dossier.individual.prenom).to eq('Jean')
        end

        context 'switching from for_tiers to for self' do
          before { dossier.update_columns(for_tiers: true) }

          it 'keeps individual' do
            dossier.assign_for_tiers(false)

            expect(dossier.for_tiers).to be false
            expect(dossier.mandataire_first_name).to be_nil
            expect(dossier.mandataire_last_name).to be_nil
            expect(dossier.individual.nom).to eq('Dupont')
            expect(dossier.individual.prenom).to eq('Jean')
          end
        end
      end
    end

    describe '#last_booked_rdv' do
      let(:dossier) { dossiers.brouillon }
      let(:instructeur) { instructeurs.default }

      context 'when there are no booked RDVs' do
        it 'returns nil' do
          expect(dossier.last_booked_rdv).to be_nil
        end
      end

      context 'when there are RDVs' do
        let!(:booked1) { create(:rdv, :booked, dossier: dossier, instructeur: instructeur, starts_at: 1.day.from_now) }
        let!(:booked2) { create(:rdv, :booked, dossier: dossier, instructeur: instructeur, starts_at: 2.days.from_now) }
        let!(:not_booked) { create(:rdv, dossier: dossier, instructeur: instructeur, starts_at: 3.days.from_now) }

        it 'returns the RDV with the latest starts_at' do
          expect(dossier.last_booked_rdv).to eq(booked2)
        end
      end
    end
  end

  context 'when dossier is followed' do
    let(:instructeur) { instructeurs.default }
    let(:date1) { 1.day.ago }
    let(:date2) { 1.hour.ago }
    let(:date3) { 1.minute.ago }
    let(:dossier) do
      d = dossiers.brouillon
      travel_to(date1)
      d.passer_en_construction!
      travel_to(date2)
      d.passer_en_instruction!(instructeur: instructeur)
      travel_to(date3)
      d.accepter!(instructeur: instructeur, motivation: "Motivation")
      travel_back
      d.reload
    end

    describe "followers_instructeurs" do
      let(:non_following_instructeur) { instructeurs.admin }
      subject { dossier.followers_instructeurs }

      it do
        expect(subject).to eq [instructeur]
        expect(subject).not_to include(non_following_instructeur)
      end
    end
  end

  describe "#text_summary" do
    context 'when the dossier has been submitted' do
      let(:dossier) { dossiers.en_construction.tap { it.update_columns(depose_at: "31/12/2010".to_date) } }

      subject { dossier.text_summary }

      it { is_expected.to eq("Dossier déposé le 31/12/2010 sur la démarche Démarche de démonstration gérée par l’organisme Service de démonstration") }
    end

    context 'when the dossier has not been submitted' do
      let(:dossier) { dossiers.brouillon }

      subject { dossier.text_summary }

      it { is_expected.to eq("Dossier en brouillon répondant à la démarche Démarche de démonstration gérée par l’organisme Service de démonstration") }
    end
  end

  describe '#avis_for' do
    let(:instructeur) { instructeurs.default }
    let(:expert_1) { experts.default }
    let(:procedure) { procedures.individual }
    let(:dossier) { dossiers.en_construction }
    let(:experts_procedure) { experts_procedures.default }
    let(:expert_2) { experts.second }
    let(:experts_procedure_2) { experts_procedures.second }

    context 'when there is a public advice asked from the dossiers instructeur' do
      let!(:avis) { create(:avis, dossier: dossier, claimant: instructeur, experts_procedure: experts_procedure, confidentiel: false) }

      it do
        expect(dossier.avis_for_expert(expert_1)).to match([avis])
        expect(dossier.avis_for_expert(expert_2)).to match([avis])
      end
    end

    context 'when there is a private advice asked from the dossiers instructeur' do
      let!(:avis) { create(:avis, dossier: dossier, claimant: instructeur, experts_procedure: experts_procedure, confidentiel: true) }

      it do
        expect(dossier.avis_for_expert(expert_1)).to match([avis])
        expect(dossier.avis_for_expert(expert_2)).not_to match([avis])
      end
    end

    context 'when there is a public advice asked from one instructeur to an expert' do
      let!(:avis_1) { create(:avis, dossier: dossier, claimant: instructeur, experts_procedure: experts_procedure, confidentiel: false) }
      let!(:avis_2) { create(:avis, dossier: dossier, claimant: instructeur, experts_procedure: experts_procedure_2, confidentiel: false) }

      it do
        expect(dossier.avis_for_expert(expert_1)).to match([avis_1, avis_2])
        expect(dossier.avis_for_expert(expert_2)).to match([avis_1, avis_2])
      end
    end

    context 'when there is a private advice asked from one instructeur to an expert' do
      let!(:avis_1) { create(:avis, dossier: dossier, claimant: instructeur, experts_procedure: experts_procedure, confidentiel: true) }
      let!(:avis_2) { create(:avis, dossier: dossier, claimant: instructeur, experts_procedure: experts_procedure_2, confidentiel: true) }

      it do
        expect(dossier.avis_for_expert(expert_1)).to match([avis_1])
        expect(dossier.avis_for_expert(expert_2)).to match([avis_2])
      end
    end

    context 'when there are private avis asked from one expert to another expert' do
      let!(:avis_1) { create(:avis, dossier: dossier, claimant: expert_1, experts_procedure: experts_procedure_2, confidentiel: true) }
      let!(:avis_2) { create(:avis, dossier: dossier, claimant: expert_2, experts_procedure: experts_procedure, confidentiel: true) }

      it 'experts can see both asked and received avis' do
        expect(dossier.avis_for_expert(expert_1)).to match([avis_1, avis_2])
        expect(dossier.avis_for_expert(expert_2)).to match([avis_1, avis_2])
      end
    end

    context 'when there are public avis asked from one expert to another expert' do
      let!(:avis_1) { create(:avis, dossier: dossier, claimant: expert_1, experts_procedure: experts_procedure_2, confidentiel: false) }
      let!(:avis_2) { create(:avis, dossier: dossier, claimant: expert_2, experts_procedure: experts_procedure, confidentiel: false) }

      it 'experts can see both asked and received avis' do
        expect(dossier.avis_for_expert(expert_1)).to match([avis_1, avis_2])
        expect(dossier.avis_for_expert(expert_2)).to match([avis_1, avis_2])
      end
    end

    context 'when they are a lot of advice' do
      let!(:avis_1) { create(:avis, dossier: dossier, claimant: expert_1, experts_procedure: experts_procedure_2, confidentiel: false, created_at: Time.zone.parse('10/01/2010')) }
      let!(:avis_2) { create(:avis, dossier: dossier, claimant: expert_1, experts_procedure: experts_procedure_2, confidentiel: false, created_at: Time.zone.parse('9/01/2010')) }
      let!(:avis_3) { create(:avis, dossier: dossier, claimant: expert_1, experts_procedure: experts_procedure_2, confidentiel: false, created_at: Time.zone.parse('11/01/2010')) }

      it { expect(dossier.avis_for_expert(expert_1)).to match([avis_2, avis_1, avis_3]) }
    end

    context 'when they are a advice published on another dossier' do
      let!(:avis) { create(:avis, dossier: dossiers.brouillon, claimant: instructeur, experts_procedure: experts_procedure, confidentiel: false, created_at: Time.zone.parse('9/01/2010')) }

      it { expect(dossier.avis_for_expert(expert_1)).to match([]) }
    end
  end

  describe '.ordered_for_export' do
    let(:procedure) { procedures.entreprise }
    let!(:dossier2) { create(:dossier, :with_entreprise, procedure: procedure, state: Dossier.states.fetch(:en_construction), depose_at: Time.zone.parse('03/01/2010')) }
    let!(:dossier3) { create(:dossier, :with_entreprise, procedure: procedure, state: Dossier.states.fetch(:en_instruction), depose_at: Time.zone.parse('01/01/2010')) }
    let!(:dossier4) { create(:dossier, :with_entreprise, procedure: procedure, state: Dossier.states.fetch(:en_instruction), archived: true, depose_at: Time.zone.parse('02/01/2010')) }

    subject { procedure.dossiers.where(id: [dossier2, dossier3, dossier4]).ordered_for_export }

    it { is_expected.to match([dossier3, dossier4, dossier2]) }
  end

  describe '.for_api_v2' do
    let(:dossier) { dossiers.en_construction }

    subject { Dossier.for_api_v2.find(dossier.id) }

    # Types::DossierType#attestation reads both templates, so neither must be lazy loaded
    it 'preloads both attestation templates' do
      expect(subject.association(:attestation_acceptation_template)).to be_loaded
      expect(subject.association(:attestation_refus_template)).to be_loaded
    end
  end

  describe "#assign_to_groupe_instructeur" do
    let(:procedure) { procedures.brouillon }
    let(:new_groupe_instructeur_new_procedure) { create(:groupe_instructeur) }
    let(:new_instructeur) { create(:instructeur) }
    let(:new_groupe_instructeur) { create(:groupe_instructeur, procedure: procedure, instructeurs: [new_instructeur]) }
    let(:dossier) { create(:dossier, :en_construction, procedure: procedure) }

    it "can change groupe instructeur" do
      dossier.assign_to_groupe_instructeur(new_groupe_instructeur_new_procedure, DossierAssignment.modes.fetch(:auto))
      expect(dossier.groupe_instructeur).not_to eq(new_groupe_instructeur_new_procedure)
    end

    it "can not change groupe instructeur if new groupe is from another procedure" do
      dossier.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto))
      expect(dossier.groupe_instructeur).to eq(new_groupe_instructeur)
    end

    context "when the groupe instructeur change" do
      let(:procedure) { procedures.brouillon }
      let(:instructeur) { create(:instructeur) }
      let(:new_instructeur) { create(:instructeur) }
      let(:previous_groupe_instructeur) { create(:groupe_instructeur, procedure:, instructeurs: [instructeur]) }
      let(:dossier) { create(:dossier, :en_construction, groupe_instructeur: previous_groupe_instructeur, procedure:) }

      context "when an instructeur of the previous groupe is not is the new groupe" do
        let(:new_groupe_instructeur) { create(:groupe_instructeur, procedure:, instructeurs: [new_instructeur]) }

        context "when this instructeur has notifications on the dossier" do
          let!(:notification) { create(:dossier_notification, dossier:, instructeur:) }

          it "destroys all of its notifications" do
            dossier.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto))
            expect(DossierNotification.all).not_to include(notification)
          end
        end
      end

      context "when an instructeur is in both the previous groupe and the new groupe" do
        let(:new_groupe_instructeur) { create(:groupe_instructeur, procedure:, instructeurs: [instructeur, new_instructeur]) }

        context "when this instructeur has notifications on the dossier" do
          let!(:notification) { create(:dossier_notification, dossier:, instructeur:) }

          it "does not destroy its notifications" do
            dossier.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto))
            expect(DossierNotification.all).to include(notification)
          end
        end

        context "when this instructeur has already had a previous notification" do
          let!(:instructeur_procedure) { create(:instructeurs_procedure, instructeur:, procedure:, display_dossier_modifie_notifications: 'all') }

          before { dossier.update!(last_champ_updated_at: Time.zone.now, depose_at: Time.zone.yesterday) }

          it "does not refresh a previous notification" do
            dossier.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto))
            expect(DossierNotification.where(instructeur:, dossier:, notification_type: :dossier_modifie)).to be_empty
          end
        end
      end

      context "when an instructeur of the new groupe is not is the previous groupe" do
        let(:new_groupe_instructeur) { create(:groupe_instructeur, procedure:, instructeurs: [new_instructeur]) }
        let!(:instructeur_procedure) { create(:instructeurs_procedure, instructeur: new_instructeur, procedure:, display_dossier_modifie_notifications: 'followed') }

        before { dossier.update!(last_champ_updated_at: Time.zone.now, depose_at: Time.zone.yesterday) }

        it "refreshes notifications for which the new instructeur has an 'all' preference" do
          dossier.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto))
          expect(DossierNotification.where(instructeur: new_instructeur, dossier:, notification_type: :dossier_modifie)).to be_empty
          expect(DossierNotification.where(instructeur: new_instructeur, dossier:, notification_type: :dossier_depose)).to be_present
        end
      end

      context "when dossier must have a non customisable notification" do
        let(:new_groupe_instructeur) { create(:groupe_instructeur, procedure:, instructeurs: [new_instructeur]) }

        context "when notification is dossier_expirant" do
          let(:procedure) { procedures.brouillon }
          let(:dossier) { create(:dossier, :accepte, procedure:) }
          before { dossier.update(expired_at: 1.week.from_now) }

          it "refreshes notifications for new instructeur" do
            dossier.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto))

            notification = DossierNotification.find_by!(instructeur: new_instructeur, dossier:, notification_type: :dossier_expirant)
            expect(notification.display_at.to_date).to eq(1.week.ago.to_date)
          end
        end

        context "when notification is dossier_suppression" do
          context "when dossier is expired" do
            before { dossier.update(hidden_by_expired_at: Time.zone.yesterday) }

            it "refreshes notifications for new instructeur" do
              dossier.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto))

              notification = DossierNotification.find_by!(instructeur: new_instructeur, dossier:, notification_type: :dossier_suppression)
              expect(notification.display_at.to_date).to eq(Time.zone.yesterday.to_date)
            end
          end

          context "when dossier is hidden by administration and by user" do
            before { dossier.update(hidden_by_administration_at: Time.zone.yesterday, hidden_by_user_at: 1.week.ago) }

            it "refreshes notifications for new instructeur" do
              dossier.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto))

              notification = DossierNotification.find_by!(instructeur: new_instructeur, dossier:, notification_type: :dossier_suppression)
              expect(notification.display_at.to_date).to eq(Time.zone.yesterday.to_date)
            end
          end
        end
      end
    end
  end

  describe "#unfollow_stale_instructeurs" do
    let(:procedure) { procedures.individual }
    let(:instructeur) { instructeurs.admin }
    let(:new_groupe_instructeur) { create(:groupe_instructeur, procedure: procedure) }
    let(:instructeur2) { create(:instructeur, groupe_instructeurs: [procedure.defaut_groupe_instructeur, new_groupe_instructeur]) }
    let(:dossier) { dossiers.en_construction }
    let(:last_operation) { DossierOperationLog.last }

    before do
      allow(DossierMailer).to receive(:notify_groupe_instructeur_changed).and_return(double(deliver_later: nil))
    end

    it "unfollows stale instructeurs when groupe instructeur change" do
      instructeur.follow(dossier)
      instructeur2.follow(dossier)
      dossier.reload.assign_to_groupe_instructeur(new_groupe_instructeur, DossierAssignment.modes.fetch(:auto), procedure.administrateurs.first)

      expect(dossier.followers_instructeurs).not_to include(instructeur)
      expect(dossier.followers_instructeurs).to include(instructeur2)

      expect(DossierMailer).to have_received(:notify_groupe_instructeur_changed).with(instructeur, dossier)
      expect(DossierMailer).not_to have_received(:notify_groupe_instructeur_changed).with(instructeur2, dossier)

      expect(last_operation.operation).to eq("changer_groupe_instructeur")
      expect(last_operation.dossier).to eq(dossier)
      expect(last_operation.automatic_operation?).to be_falsey
    end

    it "resets the followers_instructeurs association cache" do
      instructeur.follow(dossier)
      instructeur2.follow(dossier)

      dossier.send(:unfollow_stale_instructeurs)

      expect(dossier.followers_instructeurs).not_to include(instructeur)
      expect(dossier.followers_instructeurs).to include(instructeur2)
    end
  end

  describe "#send_dossier_received" do
    let(:dossier) { dossiers.en_construction }
    let(:instructeur) { instructeurs.default }

    before do
      allow(NotificationMailer).to receive(:send_en_instruction_notification).and_return(double(deliver_later: nil))
    end

    it "sends an email when the dossier becomes en_instruction" do
      dossier.passer_en_instruction!(instructeur: instructeur)
      expect(NotificationMailer).to have_received(:send_en_instruction_notification).with(dossier)
    end

    it "does not an email when the dossier becomes accepte" do
      dossier.accepte!
      expect(NotificationMailer).to_not have_received(:send_en_instruction_notification)
    end
  end

  describe "#unspecified_attestation_champs" do
    def public_type_de_champs
      [
        { libelle: "specified champ-in-title" },
        { libelle: "unspecified champ-in-title" },
        { libelle: "specified champ-in-body" },
        { libelle: "unspecified champ-in-body" },
      ]
    end

    def private_type_de_champs
      [
        { libelle: "specified annotation privée-in-title" },
        { libelle: "unspecified annotation privée-in-title" },
        { libelle: "specified annotation privée-in-body" },
        { libelle: "unspecified annotation privée-in-body" },
      ]
    end

    let_it_be(:procedure, reload: true) { create(:procedure, public_type_de_champs:, private_type_de_champs:) }
    let_it_be(:dossier, reload: true) { create(:dossier, :en_instruction, procedure:) }

    before do
      procedure.attestation_acceptation_template = attestation_acceptation_template if attestation_acceptation_template

      (dossier.public_root_champs + dossier.private_root_champs)
        .filter { |c| c.libelle.match?(/^specified/) }
        .each { |c| c.update_attribute(:value, "specified") }
    end

    subject { dossier.unspecified_attestation_champs(AttestationTemplate.kinds.fetch(:acceptation)).map(&:libelle) }

    context "without attestation template" do
      let(:attestation_acceptation_template) { nil }

      it { is_expected.to eq([]) }
    end

    context "with attestation template v1" do
      # Test all combinations:
      # - with tag specified and unspecified
      # - with tag in body and tag in title
      # - with tag correponding to a champ and an annotation privée
      # - with a dash in the champ libelle / tag
      let(:title) { "voici --specified champ-in-title-- un --unspecified champ-in-title-- beau --specified annotation privée-in-title-- titre --unspecified annotation privée-in-title-- non --numéro du dossier--" }
      let(:body) { "voici --specified champ-in-body-- un --unspecified champ-in-body-- beau --specified annotation privée-in-body-- body --unspecified annotation privée-in-body-- non ?" }
      let(:attestation_acceptation_template) { build(:attestation_template, title: title, body: body, activated: activated) }

      context "which is disabled" do
        let(:activated) { false }

        it '', :slow do
          is_expected.to eq([])
        end
      end

      context "which is enabled" do
        let(:activated) { true }

        it do
          is_expected.to eq([
            "unspecified champ-in-title",
            "unspecified annotation privée-in-title",
            "unspecified champ-in-body",
            "unspecified annotation privée-in-body",
          ])
        end
      end
    end

    context "with attestation template v2" do
      # Test all combinations:
      # - with tag specified and unspecified
      # - with tag correponding to a champ and an annotation privée
      let(:body) {
        [
          { "type" => "mention", "attrs" => { "id" => "tdc#{procedure.type_de_champs_for_tags.find {  _1.libelle == "unspecified champ-in-body" }.stable_id}", "label" => "unspecified champ-in-body" } },
        ]
      }
      let(:attestation_acceptation_template) { build(:attestation_template, :v2) }

      before do
        tdc_content = (public_type_de_champs + private_type_de_champs).filter_map do |tdc_config|
          next if tdc_config[:libelle].include?("in-title")

          {
            "type" => "mention",
            "attrs" => { "id" => "tdc#{procedure.type_de_champs_for_tags.find { _1.libelle == tdc_config[:libelle] }.stable_id}", "label" => tdc_config[:libelle] },
          }
        end

        json_body = attestation_acceptation_template.json_body["content"]
        attestation_acceptation_template.json_body["content"][-1]["content"].concat(tdc_content)
        attestation_acceptation_template.save!
      end

      it do
        is_expected.to eq([
          "unspecified champ-in-body",
          "unspecified annotation privée-in-body",
        ])
      end
    end

    # a champ moved into a repetition by a later revision keeps its tag in the template
    context "with a tag on a champ within a repetition" do
      let(:attestation_acceptation_template) { nil }
      let(:repetition_procedure) do
        create(:procedure, public_type_de_champs: [
          { libelle: "unspecified root champ" },
          { type: :repetition, children: [{ libelle: "champ in repetition" }] },
        ])
      end
      let(:repetition_dossier) { create(:dossier, :en_instruction, procedure: repetition_procedure) }

      before do
        mentions = ["unspecified root champ", "champ in repetition"].map do |libelle|
          stable_id = repetition_procedure.active_revision.type_de_champs.find { _1.libelle == libelle }.stable_id
          { "type" => "mention", "attrs" => { "id" => "tdc#{stable_id}", "label" => libelle } }
        end
        template = build(:attestation_template, :v2, procedure: repetition_procedure)
        template.json_body["content"][-1]["content"].concat(mentions)
        template.save!(validate: false) # saved before the move: the tags validator would reject it now
      end

      subject { repetition_dossier.unspecified_attestation_champs(AttestationTemplate.kinds.fetch(:acceptation)).map(&:libelle) }

      it { is_expected.to eq(["unspecified root champ"]) }
    end
  end

  describe 'updated_at' do
    let!(:dossier) { dossiers.en_construction }
    let(:modif_date) { Time.zone.parse('01/01/2100') }

    before { travel_to(modif_date) }

    subject do
      dossier.reload
      dossier.updated_at
    end

    it { is_expected.not_to eq(modif_date) }

    context 'when a champ is modified' do
      before { dossier.public_root_champs.first.update_attribute('value', 'yop') }

      it { is_expected.to eq(modif_date) }
    end

    context 'when a commentaire is modified' do
      before { create(:commentaire, dossier:) }

      it { is_expected.to eq(modif_date) }
    end

    context 'when an avis is modified' do
      before { create(:avis, dossier:) }

      it { is_expected.to eq(modif_date) }
    end
  end

  describe '#owner_name' do
    let(:procedure) { procedures.brouillon }
    subject { dossier.owner_name }

    context 'when there is no entreprise or individual' do
      let(:dossier) { create(:dossier, individual: nil, procedure: procedure) }

      it { is_expected.to be_nil }
    end

    context 'when there is entreprise' do
      let(:dossier) { dossiers.avec_siret }

      it { is_expected.to eq(dossier.etablissement.entreprise_raison_sociale) }
    end

    context 'when there is an individual' do
      let(:dossier) { dossiers.brouillon }

      it { is_expected.to eq("#{dossier.individual.nom} #{dossier.individual.prenom}") }
    end
  end

  describe "#hide_and_keep_track!" do
    let(:dossier) { dossiers.en_construction }
    let(:user) { dossier.user }
    let(:last_operation) { dossier.dossier_operation_logs.last }
    let(:reason) { :user_request }
    let(:message_delivery) { double(deliver_later: nil) }

    before do
      allow(DossierMailer).to receive(:notify_en_construction_deletion_to_administration).and_return(message_delivery)
      allow(Sentry).to receive(:capture_exception)
    end

    subject! { dossier.hide_and_keep_track!(user, reason) }

    context 'brouillon' do
      let(:dossier) { dossiers.brouillon }

      it 'hide the dossier' do
        expect(dossier.reload.hidden_by_user_at).to be_present
      end

      it 'does not records operation in the log' do
        expect(dossier.reload.dossier_operation_logs.last).to eq(nil)
      end
    end

    context 'en_construction' do
      it 'hide the dossier but does not discard' do
        expect(dossier.hidden_by_user_at).to be_present
      end

      it 'records the operation in the log' do
        expect(last_operation.operation).to eq("supprimer")
        expect(last_operation.automatic_operation?).to be_falsey
      end

      context 'when dossier is brouillon' do
        let(:dossier) { dossiers.brouillon }
        it 'do not notifies the procedure administrateur' do
          expect(DossierMailer).not_to have_received(:notify_en_construction_deletion_to_administration)
        end
      end

      context 'with reason: user_removed' do
        let(:reason) { :user_removed }

        it 'hide the dossier' do
          expect(dossier.hidden_by_user_at).to be_present
        end

        it 'write the good reason to hidden_by_reason' do
          expect(dossier.hidden_by_reason).to eq("user_removed")
        end
      end

      context 'notifications to administration (en_construction)' do
        let(:procedure) { procedures.individual }
        let(:instructeur) { create(:instructeur, groupe_instructeurs: [procedure.defaut_groupe_instructeur]) }
        let(:follower) { true }
        let(:instant_email_dossier_deletion) { true }
        let(:dossier) do
          dossiers.en_construction.tap do |dossier|
            create(:instructeurs_procedure, instructeur:, procedure:, instant_email_dossier_deletion:)
            dossier.followers_instructeurs << instructeur if follower
          end
        end

        it 'notifies the instructeur following the dossier' do
          expect(DossierMailer).to have_received(:notify_en_construction_deletion_to_administration).with(dossier.id, procedure.libelle, instructeur.email)
        end

        context 'when the instructeur is not follower' do
          let(:follower) { false }

          it { expect(DossierMailer).not_to have_received(:notify_en_construction_deletion_to_administration) }
        end

        context 'when the instructeur follower does not want to be notified' do
          let(:instant_email_dossier_deletion) { false }

          it { expect(DossierMailer).not_to have_received(:notify_en_construction_deletion_to_administration) }
        end

        context 'when the dossier was already in the trash' do
          let(:dossier) { super().tap { it.update_columns(hidden_by_user_at: 1.day.ago) } }

          it { expect(DossierMailer).not_to have_received(:notify_en_construction_deletion_to_administration) }
        end

        context 'when the email cannot be enqueued' do
          let(:message_delivery) { double.tap { allow(it).to receive(:deliver_later).and_raise(RedisClient::ConnectionError) } }

          it 'reports the failure without failing a deletion already committed' do
            expect(dossier.reload).to be_hidden_by_user
            expect(Sentry).to have_received(:capture_exception).with(kind_of(RedisClient::ConnectionError), tags: { dossier: dossier.id })
          end
        end

        context 'when the deletion is rolled back' do
          subject! do
            Dossier.transaction do
              dossier.hide_and_keep_track!(user, reason)
              raise ActiveRecord::Rollback
            end
          end

          it { expect(DossierMailer).not_to have_received(:notify_en_construction_deletion_to_administration) }
        end
      end
    end

    context 'termine' do
      let(:dossier) { dossiers.accepte.tap { it.update_columns(hidden_by_administration_at: 1.hour.ago) } }
      before { subject }

      it 'affect the right deletion reason to the dossier' do
        expect(dossier.hidden_by_reason).to eq("user_request")
      end

      context "when the instructeur hide the dossier" do
        let(:user) { create(:instructeur) }
        let(:reason) { :instructeur_request }

        context "when the dossier is already hidden by user" do
          let(:dossier) { dossiers.accepte.tap { it.update_columns(hidden_by_user_at: Time.zone.yesterday) } }

          it "creates dossier_suppression notification with correct delay" do
            subject
            notifications = DossierNotification.where(dossier:)
            expect(notifications.count).to eq(1)

            notification = notifications.first
            expect(notification.instructeur_id).to eq(dossier.groupe_instructeur.instructeur_ids.first)
            expect(notification.notification_type).to eq("dossier_suppression")
            expect(notification.display_at.to_date).to eq(Time.zone.now.to_date)
          end
        end

        context "when the dossier is not hidden by user" do
          let(:dossier) { dossiers.accepte }

          it "does not create dossier_suppression notification" do
            expect { subject }.not_to change { DossierNotification.count }
          end
        end
      end

      context "when the user hide the dossier" do
        context "when the dossier is already hidden by administration" do
          let(:dossier) { dossiers.accepte.tap { it.update_columns(hidden_by_administration_at: Time.zone.yesterday) } }

          it "creates dossier_suppression notification with correct delay" do
            subject
            notifications = DossierNotification.where(dossier:)
            expect(notifications.count).to eq(1)

            notification = notifications.first
            expect(notification.instructeur_id).to eq(dossier.groupe_instructeur.instructeur_ids.first)
            expect(notification.notification_type).to eq("dossier_suppression")
            expect(notification.display_at.to_date).to eq(Time.zone.now.to_date)
          end
        end

        context "when the dossier is not hidden by administration" do
          let(:dossier) { dossiers.accepte }

          it "does not create dossier_suppression notification" do
            expect { subject }.not_to change { DossierNotification.count }
          end
        end
      end

      context "when the dossier expires" do
        # The badge is created within the let: the outer subject! runs before a let! of this context would.
        let(:dossier) do
          dossiers.accepte.tap do
            create(:dossier_notification, dossier: it, instructeur_id: it.groupe_instructeur.instructeur_ids.first, notification_type: :dossier_expirant)
          end
        end
        let(:user) { :automatic }
        let(:reason) { :expired }

        it "replaces the dossier_expirant notification with a dossier_suppression one" do
          subject
          notifications = DossierNotification.where(dossier:)
          expect(notifications.pluck(:notification_type).uniq).to eq(["dossier_suppression"])
          expect(notifications.pluck(:instructeur_id)).to match_array(dossier.groupe_instructeur.instructeur_ids)
          expect(notifications.pluck(:display_at).map(&:to_date).uniq).to eq([Time.zone.today])
        end
      end
    end
  end

  describe 'webhook' do
    let(:dossier) { dossiers.brouillon }
    let(:instructeur) { instructeurs.default }

    it 'should not call webhook' do
      expect {
        dossier.accepte!
      }.to_not have_enqueued_job(WebHookJob)
    end

    it 'should not call webhook with empty value' do
      dossier.procedure.update_column(:web_hook_url, '')

      expect {
        dossier.accepte!
      }.to_not have_enqueued_job(WebHookJob)
    end

    it 'should not call webhook with blank value' do
      dossier.procedure.update_column(:web_hook_url, '   ')

      expect {
        dossier.accepte!
      }.to_not have_enqueued_job(WebHookJob)
    end

    it 'should call webhook' do
      dossier.procedure.update_column(:web_hook_url, '/webhook.json')

      expect {
        dossier.update_column(:conservation_extension, 'P1W')
      }.to_not have_enqueued_job(WebHookJob)

      expect {
        dossier.passer_en_construction!
      }.to have_enqueued_job(WebHookJob).with(dossier.procedure.id, dossier.id, 'en_construction', anything)

      expect {
        dossier.update_column(:conservation_extension, 'P2W')
      }.to_not have_enqueued_job(WebHookJob)

      expect {
        dossier.passer_en_instruction!(instructeur: instructeur)
      }.to have_enqueued_job(WebHookJob).with(dossier.procedure.id, dossier.id, 'en_instruction', anything)
    end
  end

  describe "#can_transition_to_en_construction?" do
    subject { dossier.can_transition_to_en_construction? }

    context "dossier state is brouillon" do
      let(:dossier) { dossiers.brouillon }
      it { is_expected.to be true }

      context "procedure is closed" do
        before { dossier.procedure.close! }
        it { is_expected.to be false }
      end
    end

    context "dossier state is en_construction" do
      let(:dossier) { dossiers.en_construction }
      it { is_expected.to be false }
    end

    context "dossier state is en_instruction" do
      let(:dossier) { dossiers.en_instruction }
      it { is_expected.to be false }
    end

    context "dossier state is accepte" do
      let(:dossier) { dossiers.accepte }
      it { is_expected.to be false }
    end

    context "dossier state is refuse" do
      let(:dossier) { dossiers.refuse }
      it { is_expected.to be false }
    end

    context "dossier state is sans_suite" do
      let(:dossier) { create(:dossier, state: Dossier.states.fetch(:sans_suite), procedure: procedures.individual) }
      it { is_expected.to be false }
    end
  end

  describe "#messagerie_available?" do
    let(:dossier) { dossiers.brouillon }

    subject { dossier.messagerie_available? }

    context "dossier is brouillon" do
      before { dossier.state = Dossier.states.fetch(:brouillon) }

      it { is_expected.to be false }
    end

    context "dossier is submitted" do
      before { dossier.state = Dossier.states.fetch(:en_instruction) }

      it { is_expected.to be true }
    end

    context "dossier is archived" do
      before { dossier.archived = true }

      it { is_expected.to be false }
    end
  end

  describe "#avis_creatable?" do
    let(:dossier) { dossiers.en_instruction }

    subject { dossier.avis_creatable? }

    shared_examples "matching the avis_creatable scope" do |expected|
      it do
        is_expected.to be expected
        expect(Dossier.where(id: dossier.id).avis_creatable.exists?).to be expected
      end
    end

    context "when the dossier is not termine and the procedure allows expert review" do
      it_behaves_like "matching the avis_creatable scope", true
    end

    context "when the dossier is termine" do
      let(:dossier) { dossiers.accepte }

      it_behaves_like "matching the avis_creatable scope", false
    end

    context "when the procedure disallows expert review" do
      before { dossier.procedure.update!(allow_expert_review: false) }

      it_behaves_like "matching the avis_creatable scope", false
    end
  end

  describe '#can_repasser_en_construction?' do
    let(:dossier) { dossiers.en_instruction }
    it { expect(dossier.can_repasser_en_construction?).to be_truthy }

    context 'when procedure is sva' do
      let(:dossier) { create(:dossier, :en_instruction, procedure: procedures.sva) }

      it { expect(dossier.can_repasser_en_construction?).to be_falsey }

      context 'once the rule is disabled, on a dossier it already dated' do
        let(:dossier) { create(:dossier, :en_instruction, procedure: procedures.sva, sva_svr_decision_on: 10.days.from_now) }

        before { procedures.sva.update_column(:sva_svr, procedures.sva.sva_svr.merge('disabled_at' => Time.current.iso8601)) }

        it { expect(dossier.can_repasser_en_construction?).to be_falsey }
      end
    end
  end

  describe '#can_passer_en_instruction?' do
    let(:dossier) { dossiers.en_construction }

    it { expect(dossier.can_passer_en_instruction?).to be_truthy }

    context 'when there is a pending correction' do
      before { create(:dossier_correction, dossier:) }

      it { expect(dossier.can_passer_en_instruction?).to be_truthy }
    end

    context 'when there is a pending correction with procedure blocking_pending_correction feature' do
      let(:resolved_at) { nil }

      before do
        Flipper.enable(:blocking_pending_correction, dossier.procedure)
        create(:dossier_correction, dossier:, resolved_at: resolved_at)
      end

      it { expect(dossier.can_passer_en_instruction?).to be_falsey }

      context 'when there is a resolved correction' do
        let(:resolved_at) { Time.current }

        it { expect(dossier.can_passer_en_instruction?).to be_truthy }
      end
    end
  end

  describe '#can_passer_automatiquement_en_instruction?' do
    let(:dossier) do
      dossiers.en_construction.tap do |d|
        d.update_columns(declarative_triggered_at:) if declarative_triggered_at
      end
    end
    let(:declarative_triggered_at) { nil }

    it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_falsey }

    context 'when dossier is declarative' do
      before { dossier.procedure.update(declarative_with_state: :en_instruction) }

      context 'when dossier never transitioned' do
        it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_truthy }
      end

      context 'when dossier transitioned before' do
        let(:declarative_triggered_at) { 1.day.ago }

        it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_falsey }
      end

      context 'when dossier was deleted by the usager' do
        before { dossier.update_columns(hidden_by_user_at: 1.hour.ago) }

        it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_falsey }
      end
    end

    context 'when procedure has auto archive set' do
      before { dossier.procedure.update(auto_archive_on: 1.day.ago) }

      it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_truthy }

      context 'when dossier was deleted by the usager' do
        before { dossier.update_columns(hidden_by_user_at: 1.hour.ago) }

        it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_falsey }
      end

      context 'when auto_archive_on is in the future' do
        before { dossier.procedure.update(auto_archive_on: 1.day.from_now) }

        it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_falsey }
      end

      context 'when dossier transitioned before' do
        let(:declarative_triggered_at) { 1.day.ago }

        it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_truthy }
      end

      context 'when there are pending correction' do
        before { create(:dossier_correction, dossier:) }

        it "can't passe en instruction" do
          expect(dossier.can_passer_automatiquement_en_instruction?).to be_falsey
          expect(dossier.pending_correction?).to be_truthy
        end
      end
    end

    context 'when procedure has sva or svr enabled' do
      let(:procedure) { procedures.sva }
      let(:dossier) { create(:dossier, :en_construction, procedure:) }

      it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_truthy }

      context 'when dossier was already processed by sva' do
        let(:dossier) { create(:dossier, :en_construction, procedure:, sva_svr_decision_triggered_at: 1.hour.ago) }

        it { expect(dossier.can_passer_automatiquement_en_instruction?).to be_falsey }
      end
    end
  end

  describe '#can_accepter_automatiquement?' do
    let(:dossier) do
      dossiers.send(initial_state).tap do |d|
        d.update_columns(declarative_triggered_at:) if declarative_triggered_at
      end
    end
    let(:initial_state) { :en_construction }
    let(:declarative_triggered_at) { nil }

    it { expect(dossier.can_accepter_automatiquement?).to be_falsey }

    context 'when dossier is declarative' do
      before { dossier.procedure.update(declarative_with_state: :accepte) }

      context 'when dossier never transitioned' do
        it { expect(dossier.can_accepter_automatiquement?).to be_truthy }
      end

      context 'when dossier was deleted by the usager' do
        before { dossier.update_columns(hidden_by_user_at: 1.hour.ago) }

        it { expect(dossier.can_accepter_automatiquement?).to be_falsey }
      end

      context 'when dossier transitioned before' do
        let(:declarative_triggered_at) { 1.day.ago }

        it { expect(dossier.can_accepter_automatiquement?).to be_falsey }
      end
    end

    context 'when procedure is sva/svr' do
      let(:decision) { :sva }
      let(:initial_state) { :en_instruction }

      before do
        dossier.procedure.update!(sva_svr: SVASVRConfiguration.new(decision:).attributes)
        dossier.update!(sva_svr_decision_on: Date.current)
      end

      it { expect(dossier.can_accepter_automatiquement?).to be_truthy }

      context 'when sva_svr_decision_on is in the future' do
        before { dossier.update!(sva_svr_decision_on: 1.day.from_now) }

        it { expect(dossier.can_accepter_automatiquement?).to be_falsey }
      end

      context 'when dossier has pending correction' do
        let(:dossier) { dossiers.en_construction }
        let!(:dossier_correction) { create(:dossier_correction, dossier:) }

        it { expect(dossier.can_accepter_automatiquement?).to be_falsey }
      end

      context 'when decision is svr' do
        let(:decision) { :svr }

        it { expect(dossier.can_accepter_automatiquement?).to be_falsey }
      end

      context 'when dossier was already processed by sva' do
        before { dossier.update!(sva_svr_decision_triggered_at: 1.hour.ago) }

        it { expect(dossier.can_accepter_automatiquement?).to be_falsey }
      end
    end
  end

  describe '#can_refuser_automatiquement?' do
    let(:dossier) { dossiers.send(initial_state) }
    let(:initial_state) { :en_instruction }

    it { expect(dossier.can_refuser_automatiquement?).to be_falsey }

    context 'when procedure is sva/svr' do
      let(:decision) { :svr }

      before do
        dossier.procedure.update!(sva_svr: SVASVRConfiguration.new(decision:).attributes)
        dossier.update!(sva_svr_decision_on: Date.current)
      end

      it { expect(dossier.can_refuser_automatiquement?).to be_truthy }

      context 'when procedure is svr' do
        let(:decision) { :svr }

        before do
          dossier.procedure.update!(sva_svr: SVASVRConfiguration.new(decision:).attributes)
          dossier.update!(sva_svr_decision_on: Date.current)
        end

        it { expect(dossier.can_refuser_automatiquement?).to be_truthy }

        context 'when sva_svr_decision_on is in the future' do
          before { dossier.update!(sva_svr_decision_on: 1.day.from_now) }

          it { expect(dossier.can_refuser_automatiquement?).to be_falsey }
        end

        context 'when dossier has pending correction' do
          let(:dossier) { dossiers.en_construction }
          let!(:dossier_correction) { create(:dossier_correction, dossier:) }

          it { expect(dossier.can_refuser_automatiquement?).to be_falsey }
        end

        context 'when decision is sva' do
          let(:decision) { :sva }

          it { expect(dossier.can_refuser_automatiquement?).to be_falsey }
        end

        context 'when dossier was already processed by svr' do
          before { dossier.update!(sva_svr_decision_triggered_at: 1.hour.ago) }

          it { expect(dossier.can_refuser_automatiquement?).to be_falsey }
        end
      end
    end
  end

  describe "can't transition to terminer while a SIRET waits for the API" do
    let(:instructeur) { instructeurs.default }
    let(:motivation) { 'motivation' }

    context "when dossier is en_instruction" do
      let(:dossier_incomplete) { create(:dossier, :en_instruction, :with_unverified_demandeur_siret, procedure: procedures.entreprise) }
      let(:dossier_ok) { create(:dossier, :en_instruction, :with_entreprise, procedure: procedures.entreprise) }

      it "can't accepter" do
        expect(dossier_incomplete.may_accepter?(instructeur:, motivation:)).to be_falsey
        expect(dossier_ok.accepter(instructeur:, motivation:)).to be_truthy
      end

      it "can't refuser" do
        expect(dossier_incomplete.may_refuser?(instructeur:, motivation:)).to be_falsey
        expect(dossier_ok.may_refuser?(instructeur:, motivation:)).to be_truthy
      end

      it "can't classer_sans_suite" do
        expect(dossier_incomplete.may_classer_sans_suite?(instructeur:, motivation:)).to be_falsey
        expect(dossier_ok.may_classer_sans_suite?(instructeur:, motivation:)).to be_truthy
      end
    end

    context "when dossier is en_construction" do
      let(:dossier_incomplete) { create(:dossier, :en_construction, :with_unverified_demandeur_siret, :with_declarative_accepte, procedure: procedures.entreprise) }
      let(:dossier_ok) { create(:dossier, :en_construction, :with_entreprise, :with_declarative_accepte, procedure: procedures.entreprise) }

      it "can't accepter_automatiquement" do
        expect(dossier_incomplete.may_accepter_automatiquement?(instructeur:, motivation:)).to be_falsey
        expect(dossier_ok.accepter_automatiquement(instructeur:, motivation:)).to be_truthy
      end
    end

    context "when a SIRET champ is degraded, without any etablissement" do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :siret }]) }
      let(:dossier_incomplete) { create(:dossier, :en_instruction, :with_populated_champs, procedure:) }
      let(:dossier_ok) { create(:dossier, :en_instruction, :with_populated_champs, procedure:) }

      before do
        dossier_incomplete.champ_data.first
          .update_columns(external_state: 'degraded', etablissement_id: nil, value: '30613890001294')
        dossier_incomplete.reload
      end

      it "can't accepter: the SIRET was never resolved" do
        expect(dossier_incomplete.may_accepter?(instructeur:, motivation:)).to be_falsey
        expect(dossier_ok.may_accepter?(instructeur:, motivation:)).to be_truthy
      end
    end

    describe '#unverified_data_labels' do
      let(:procedure) { create(:procedure, for_individual: false, public_type_de_champs: [{ type: :siret, libelle: 'Numéro SIRET' }, { type: :rna, libelle: 'Numéro RNA' }]) }
      let(:dossier) { create(:dossier, :en_instruction, :with_unverified_demandeur_siret, :with_populated_champs, procedure:) }

      before do
        dossier.champ_data.each { _1.update_columns(external_state: 'degraded') }
        dossier.reload
      end

      it 'names every identifier the instructeur waits for' do
        expect(dossier.unverified_data_labels).to eq("le SIRET du demandeur, « Numéro SIRET » et « Numéro RNA »")
      end
    end

    context 'when the demandeur SIRET waits for the API, without any etablissement' do
      let(:dossier) { dossiers.entreprise_en_instruction }

      before do
        dossier.etablissement.destroy!
        dossier.reload.create_demandeur_siret!(siret: '30613890001294', external_state: 'degraded')
        dossier.reload
      end

      it 'reads the SIRET the usager typed' do
        expect(dossier.siret).to eq('30613890001294')
        expect(dossier.siren).to eq('306138900')
        expect(dossier.owner_name).to eq('SIRET 306 138 900 01294 (données liées au SIRET en attente de récupération)')
      end

      it "can't accepter, and names the SIRET it waits for" do
        expect(dossier.may_accepter?(instructeur:, motivation:)).to be_falsey
        expect(dossier.unverified_data_labels).to eq('le SIRET du demandeur')
      end

      context 'when the SIRET turned out unknown' do
        before { dossier.demandeur_siret.update_columns(external_state: 'external_error') }

        it 'no longer blocks the decision' do
          expect(dossier.reload.may_accepter?(instructeur:, motivation:)).to be_truthy
        end
      end

      context 'when the SIRET turned out not diffusible' do
        before do
          dossier.demandeur_siret.update_columns(external_state: 'external_error',
            fetch_external_data_exceptions: [ExternalDataException.new(error: 'unavailable_for_legal_reasons', code: 451)])
        end

        it 'hands its error code to the component' do
          expect(dossier.reload.demandeur_siret_component_args('instructeur')[:error_code]).to eq(451)
        end
      end
    end
  end

  describe "can't transition to terminer when annotations privees are not valid" do
    let(:instructeur) { instructeurs.default }
    let_it_be(:procedure) { create(:procedure, private_type_de_champs: [{ type: :text, mandatory: true }]) }
    let(:dossier_incomplete) { create(:dossier, :en_instruction, procedure:) }
    let(:dossier_ok) { create(:dossier, :en_instruction, :with_populated_annotations, procedure:) }

    context "when dossier is en_instruction" do
      it "can't accepter" do
        expect(dossier_incomplete.may_accepter?(instructeur:)).to be_falsey
        expect(dossier_ok.accepter(instructeur:)).to be_truthy
      end
    end
  end

  describe "check simple mode options for formatted champ" do
    let(:procedure) { create(:procedure, public_type_de_champs: type_de_champs) }
    let(:dossier) { create(:dossier, procedure: procedure) }
    let(:type_de_champs) { [type_de_champ] }
    let(:type_de_champ) { { type: :formatted, formatted_mode: 'simple', letters_accepted:, numbers_accepted:, special_characters_accepted:, min_character_length:, max_character_length: } }
    let(:letters_accepted) { '1' }
    let(:numbers_accepted) { '1' }
    let(:special_characters_accepted) { '1' }
    let(:min_character_length) { "" }
    let(:max_character_length) { "" }

    before do
      champ = dossier.public_root_champs.first
      champ.value = value
      dossier.save(context: :champs_public_value)
    end

    context 'with letters forbidden' do
      let(:letters_accepted) { '0' }

      context 'with valid value' do
        let(:value) { '1234*' }
        it 'should have no error' do
          expect(dossier.errors).to be_empty
        end
      end

      context 'with invalid value' do
        let(:value) { 'azerlkj' }
        it 'should have errors' do
          expect(dossier.errors.map(&:type)).to eq [:letters_forbidden]
        end
      end
    end

    context 'with only letters accepted' do
      let(:letters_accepted) { '1' }
      let(:numbers_accepted) { '0' }
      let(:special_characters_accepted) { '0' }

      context 'with valid value' do
        let(:value) { 'oupsàèœÅ' }
        it 'should have no error' do
          expect(dossier.errors).to be_empty
        end
      end

      context 'with invalid value' do
        let(:value) { '123ab*' }
        it 'should have errors' do
          expect(dossier.errors.map(&:type)).to match_array [:numbers_forbidden, :special_characters_forbidden]
        end
      end
    end

    context 'with numbers forbidden' do
      let(:numbers_accepted) { '0' }

      context 'with valid value' do
        let(:value) { 'azer*' }
        it 'should have no error' do
          expect(dossier.errors).to be_empty
        end
      end

      context 'with invalid value' do
        let(:value) { '1234' }
        it 'should have errors' do
          expect(dossier.errors).not_to be_empty
        end
      end
    end

    context 'with special characters forbidden' do
      let(:special_characters_accepted) { '0' }

      context 'with valid value' do
        let(:value) { 'azer123' }
        it 'should have no error' do
          expect(dossier.errors).to be_empty
        end
      end

      context 'with invalid value' do
        let(:value) { '*1234' }
        it 'should have errors' do
          expect(dossier.errors).not_to be_empty
        end
      end
    end

    context 'with min charachter length' do
      let(:min_character_length) { '3' }

      context 'with valid value' do
        let(:value) { 'az*er123' }
        it 'should have no error' do
          expect(dossier.errors).to be_empty
        end
      end

      context 'with invalid value' do
        let(:value) { '*1' }
        it 'should have errors' do
          expect(dossier.errors).not_to be_empty
        end
      end
    end

    context 'with max charachter length' do
      let(:max_character_length) { '3' }

      context 'with valid value' do
        let(:value) { 'az*' }
        it 'should have no error' do
          expect(dossier.errors).to be_empty
        end
      end

      context 'with invalid value' do
        let(:value) { '*1az' }
        it 'should have errors' do
          expect(dossier.errors).not_to be_empty
        end
      end
    end
  end

  describe "check advanced mode options for formatted champ" do
    let(:procedure) { create(:procedure, public_type_de_champs: type_de_champs) }
    let(:dossier) { create(:dossier, procedure: procedure) }
    let(:type_de_champs) { [type_de_champ] }
    let(:type_de_champ) { { type: :formatted, formatted_mode: 'advanced', expression_reguliere:, expression_reguliere_exemple_text:, expression_reguliere_error_message: } }

    context "with bad example" do
      let(:expression_reguliere_exemple_text) { "01234567" }
      let(:expression_reguliere) { "[A-Z]+" }
      let(:expression_reguliere_error_message) { "Le champ doit être composé de lettres majuscules" }

      before do
        champ = dossier.public_root_champs.first
        champ.value = expression_reguliere_exemple_text
        dossier.save(context: :champs_public_value)
      end

      it 'should have errors' do
        expect(dossier.errors).not_to be_empty
        expect(dossier.errors.full_messages.join(',')).to include(dossier.public_root_champs.first.expression_reguliere_error_message)
      end
    end

    context "with good example" do
      let(:expression_reguliere_exemple_text) { "AZERTY" }
      let(:expression_reguliere) { "[A-Z]+" }
      let(:expression_reguliere_error_message) { "Le champ doit être composé de lettres majuscules" }

      before do
        champ = dossier.public_root_champs.first
        champ.value = expression_reguliere_exemple_text
        dossier.save
      end

      it 'should not have errors' do
        expect(dossier.errors).to be_empty
      end
    end
  end

  describe '#notify_draft_not_submitted' do
    let!(:user1) { create(:user) }
    let!(:user2) { create(:user) }
    let!(:procedure_near_closing) { create(:procedure, :published, auto_archive_on: Time.zone.today + Dossier::REMAINING_DAYS_BEFORE_CLOSING.days) }
    let!(:procedure_closed_later) { create(:procedure, :published, auto_archive_on: Time.zone.today + Dossier::REMAINING_DAYS_BEFORE_CLOSING.days + 1.day) }
    let!(:procedure_closed_before) { create(:procedure, :published, auto_archive_on: Time.zone.today + Dossier::REMAINING_DAYS_BEFORE_CLOSING.days - 1.day) }

    # user 1 has three draft dossiers where one is for procedure that closes in two days ==> should trigger one mail
    let!(:draft_near_closing) { create(:dossier, user: user1, procedure: procedure_near_closing) }
    let!(:draft_before) { create(:dossier, user: user1, procedure: procedure_closed_before) }
    let!(:draft_later) { create(:dossier, user: user1, procedure: procedure_closed_later) }

    # user 2 submitted a draft and en_construction dossier for the same procedure ==> should not trigger the mail
    let!(:draft_near_closing_2) { create(:dossier, :en_construction, user: user2, procedure: procedure_near_closing) }
    let!(:submitted_near_closing_2) { create(:dossier, user: user2, procedure: procedure_near_closing) }

    before do
      allow(DossierMailer).to receive(:notify_brouillon_not_submitted).and_return(double(deliver_later: nil))
      Dossier.notify_draft_not_submitted
    end

    it 'notifies draft is not submitted' do
      expect(DossierMailer).to have_received(:notify_brouillon_not_submitted).once
      expect(DossierMailer).to have_received(:notify_brouillon_not_submitted).with(draft_near_closing)
    end
  end

  describe '#geo_position' do
    let(:lat) { "46.538192" }
    let(:lon) { "2.428462" }
    let(:zoom) { "13" }

    let(:etablissement_geo_adresse_lat) { "40.7143528" }
    let(:etablissement_geo_adresse_lon) { "-74.0059731" }

    let(:result) { { lat: lat, lon: lon, zoom: zoom } }
    let(:dossier) { dossiers.brouillon }

    it 'should geolocate' do
      expect(dossier.geo_position).to eq(result)
    end

    context 'with etablissement' do
      before do
        Geocoder::Lookup::Test.add_stub(
          dossier.etablissement.geo_adresse, [
            {
              'coordinates' => [etablissement_geo_adresse_lat.to_f, etablissement_geo_adresse_lon.to_f],
            },
          ]
        )
      end

      let(:dossier) { dossiers.avec_siret }
      let(:result) { { lat: etablissement_geo_adresse_lat, lon: etablissement_geo_adresse_lon, zoom: zoom } }

      it 'should geolocate' do
        expect(dossier.geo_position).to eq(result)
      end
    end
  end

  describe '#geo_data' do
    let(:procedure) { create(:procedure, public_type_de_champs:, private_type_de_champs:) }
    let(:dossier) { create(:dossier, :with_populated_champs, :with_populated_annotations, procedure:) }
    let(:public_type_de_champs) { [] }
    let(:private_type_de_champs)  { [] }

    context "without data" do
      it { expect(dossier.geo_data?).to be_falsey }
    end

    context "with geo data in public champ" do
      let(:public_type_de_champs) { [{ type: :carte }] }

      it { expect(dossier.geo_data?).to be_truthy }
    end

    context "with geo data in private champ" do
      let(:private_type_de_champs) { [{ type: :carte }] }

      it { expect(dossier.geo_data?).to be_truthy }
    end

    context "should solve N+1 problem" do
      let(:public_type_de_champs) { [{ type: :carte }, { type: :carte }, { type: :carte }] }

      it do
        dossier.champs

        count = 0

        callback = lambda { |*_args| count += 1 }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
          dossier.geo_data?
        end

        expect(count).to eq(1)
      end
    end
  end

  describe 'dossier_operation_log after dossier deletion' do
    let(:dossier) { dossiers.brouillon }
    let(:dossier_operation_log) { create(:dossier_operation_log, dossier: dossier) }

    it 'should nullify dossier link' do
      expect(dossier_operation_log.dossier).to eq(dossier)
      expect { dossier.destroy }.not_to change { DossierOperationLog.count }
      expect(dossier_operation_log.reload.dossier).to be_nil
    end
  end

  describe 'brouillon_expired and en_construction_expired' do
    empty_seeds Dossier

    let(:administrateur) { administrateurs.default }
    let(:user) { administrateur.user }
    let(:reason) { DeletedDossier.reasons.fetch(:user_request) }

    before do
      create(:dossier, user:, procedure: procedures.individual)
      create(:dossier, :en_construction, user:, procedure: procedures.individual)
      create(:dossier, user:, procedure: procedures.individual).hide_and_keep_track!(user, reason)
      create(:dossier, :en_construction, user:, procedure: procedures.individual).hide_and_keep_track!(user, reason)

      travel_to(2.months.ago) do
        create(:dossier, user:, procedure: procedures.individual).hide_and_keep_track!(user, reason)
        create(:dossier, :en_construction, user:, procedure: procedures.individual).hide_and_keep_track!(user, reason)

        # These two procedures get discarded, so they can't share procedures.individual
        create(:dossier, user:, procedure: create(:procedure, :published)).procedure.discard_and_keep_track!(administrateur)
        create(:dossier, :en_construction, user:, procedure: create(:procedure, :published)).procedure.discard_and_keep_track!(administrateur)
      end

      travel_to(2.weeks.ago) do
        create(:dossier, user:, procedure: procedures.individual).hide_and_keep_track!(user, reason)
        create(:dossier, :en_construction, user:, procedure: procedures.individual).hide_and_keep_track!(user, reason)
      end
    end

    it do
      expect(Dossier.en_brouillon_expired_to_delete.count).to eq(2)
      expect(Dossier.en_construction_expired_to_delete.count).to eq(2)
    end
  end

  describe "discarded procedure dossier should be able to access it's procedure" do
    let(:dossier) { dossiers.brouillon }
    let(:procedure) { dossier.reload.procedure }

    before { dossier.procedure.discard! }

    it do
      expect(procedure).not_to be_nil
      expect(procedure.discarded?).to be_truthy
    end
  end

  describe "to_feature_collection" do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :carte }]) }
    let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
    let(:champ_carte) { dossier.champ_data.first }
    let(:geo_area) { build(:geo_area, :selection_utilisateur, :polygon) }

    before do
      champ_carte.update(geo_areas: [geo_area])
    end

    it 'should have all champs carto' do
      expect(dossier.to_feature_collection).to eq({
        type: 'FeatureCollection',
        id: dossier.id,
        bbox: [2.42824137210846, 46.53841410755813, 2.428439855575562, 46.538491597754714],
        features: [
          {
            type: 'Feature',
            geometry: {
              coordinates: [[[2.428439855575562, 46.538476837725796], [2.4284291267395024, 46.53842148758162], [2.4282521009445195, 46.53841410755813], [2.42824137210846, 46.53847314771794], [2.428284287452698, 46.53847314771794], [2.428364753723145, 46.538487907747864], [2.4284291267395024, 46.538491597754714], [2.428439855575562, 46.538476837725796]]],
              type: 'Polygon',
            },
            properties: {
              area: 103.6,
              champ_label: champ_carte.libelle,
              champ_id: champ_carte.stable_id,
              champ_private: false,
              dossier_id: dossier.id,
              id: geo_area.uuid,
              source: 'selection_utilisateur',
            },
          },
        ],
      })
    end
  end

  describe "with_notifiable_procedure" do
    empty_seeds Dossier

    let_it_be(:closed_procedure) { procedures.close }
    let_it_be(:unpublished_procedure) { procedures.depubliee }

    let_it_be(:dossier_on_test_procedure) { create(:dossier, procedure: procedures.brouillon) }
    let_it_be(:dossier_on_published_procedure) { create(:dossier, procedure: procedures.individual) }
    let_it_be(:dossier_on_closed_procedure) { create(:dossier, procedure: closed_procedure) }
    let_it_be(:dossier_on_unpublished_procedure) { create(:dossier, procedure: unpublished_procedure) }

    let(:notify_on_closed) { false }
    let(:dossiers) { Dossier.with_notifiable_procedure(notify_on_closed: notify_on_closed) }

    it 'should find dossiers with notifiable procedure' do
      expect(dossiers).to match_array([dossier_on_published_procedure, dossier_on_unpublished_procedure])
    end

    context 'when notify on closed is true' do
      let(:notify_on_closed) { true }

      it 'should find dossiers with notifiable procedure' do
        expect(dossiers).to match_array([dossier_on_published_procedure, dossier_on_closed_procedure, dossier_on_unpublished_procedure])
      end
    end
  end

  describe '#log_api_entreprise_job_exception' do
    let(:dossier) { dossiers.brouillon }

    context "add execption to the log" do
      before do
        dossier.log_api_entreprise_job_exception(StandardError.new('My special exception!'))
      end

      it { expect(dossier.api_entreprise_job_exceptions).to eq(['#<StandardError: My special exception!>']) }
    end
  end

  describe "#destroy" do
    let(:procedure) { create(:procedure, :with_all_champs, :with_all_annotations) }
    let(:transfer) { create(:dossier_transfer) }
    let(:dossier) { create(:dossier, :with_populated_champs, :with_populated_annotations, transfer: transfer, procedure: procedure) }

    before do
      create(:dossier, transfer: transfer)
      create(:attestation, dossier: dossier)
    end

    it "can destroy dossier, reset demarche, logg context", :slow do
      json_message = nil
      allow(Rails.logger).to receive(:info) { json_message ||= _1 }

      expect(dossier.destroy).to be_truthy
      expect { dossier.reload }.to raise_error(ActiveRecord::RecordNotFound)

      expect(JSON.parse(json_message)).to a_hash_including(
        { message: "Dossier destroyed #{dossier.id}", dossier_id: dossier.id, procedure_id: procedure.id }.stringify_keys
      )

      expect { dossier.procedure.reset! }.not_to raise_error
      expect { dossier.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe '#archivable' do
    it 'includes visible termine dossiers' do
      expect(Dossier.archivable).to include(dossiers.accepte)
    end

    it 'excludes dossiers hidden by administration' do
      dossier = dossiers.accepte.tap { it.update_columns(hidden_by_administration_at: 1.day.ago, hidden_by_reason: :instructeur_request) }
      expect(Dossier.archivable).not_to include(dossier)
    end

    it 'excludes dossiers hidden by expired' do
      dossier = dossiers.accepte.tap { it.update_columns(hidden_by_expired_at: 1.day.ago, hidden_by_reason: :expired) }
      expect(Dossier.archivable).not_to include(dossier)
    end

    it 'excludes dossiers en construction' do
      expect(Dossier.archivable).not_to include(dossiers.en_construction)
    end
  end

  describe '#archivable_in_month' do
    let(:dossier_accepte_at) { DateTime.new(2022, 3, 31, 12, 0) }
    let!(:dossier) { travel_to(dossier_accepte_at) { create(:dossier, :accepte, procedure: procedures.individual) } }

    context 'given a date' do
      let(:archive_date) { Date.new(2022, 3, 1) }
      it 'includes a dossier processed_at at last day of month' do
        expect(Dossier.archivable_in_month(archive_date)).to include(dossier)
      end
    end

    context 'given a datetime' do
      let(:archive_date) { DateTime.new(2022, 3, 1, 12, 0) }
      it 'includes a dossier processed_at at last day of month' do
        expect(Dossier.archivable_in_month(archive_date)).to include(dossier)
      end
    end

    context 'with a dossier hidden by administration' do
      let!(:hidden_dossier) do
        travel_to(dossier_accepte_at) do
          create(:dossier, :accepte, :hidden_by_administration, procedure: procedures.individual)
        end
      end

      it 'excludes hidden dossiers' do
        expect(Dossier.archivable_in_month(Date.new(2022, 3, 1))).to include(dossier)
        expect(Dossier.archivable_in_month(Date.new(2022, 3, 1))).not_to include(hidden_dossier)
      end
    end
  end

  describe '#archivable_by_month' do
    let_it_be(:groupe_instructeurs) { create(:groupe_instructeur) }
    let_it_be(:procedure) { create(:procedure, :published, groupe_instructeurs: [groupe_instructeurs]) }

    before_all do
      create_dossier_for_month(procedure, 2021, 3)
      create_dossier_for_month(procedure, 2021, 3)
      create_archived_dossier_for_month(procedure, 2021, 3)
      create_dossier_for_month(procedure, 2021, 2)
    end

    subject do
      travel_to(Time.zone.local(2021, 3, 5)) do
        Dossier.archivable_by_month(groupe_instructeurs).count
      end
    end

    it 'count dossiers_termines by month' do
      expect(count_for_month(subject, 3)).to eq 3
      expect(count_for_month(subject, 2)).to eq 1
    end

    it 'returns descending order by month' do
      expect(subject.keys.first.month).to eq 3
      expect(subject.keys.last.month).to eq 2
    end

    context 'with a dossier hidden by administration' do
      before do
        travel_to(Time.zone.local(2021, 3, 5)) do
          create(:dossier, :accepte, :hidden_by_administration, procedure:)
        end
      end

      it 'excludes hidden dossiers from count' do
        expect(count_for_month(subject, 3)).to eq 3
      end
    end
  end

  describe 'BatchOperation' do
    subject { dossiers.brouillon }
    it { is_expected.to belong_to(:batch_operation).optional }
  end

  describe '#orphan?' do
    subject(:orphan) { dossier.orphan? }

    context 'when the dossier is prefilled' do
      context 'when the dossier has a user' do
        let(:dossier) { build(:dossier, :prefilled, procedure: procedures.individual) }

        it { expect(orphan).to be_falsey }
      end

      context 'when the dossier does not have a user' do
        let(:dossier) { build(:dossier, :prefilled, user: nil, procedure: procedures.individual) }

        it { expect(orphan).to be_truthy }
      end
    end

    context 'when the dossier is not prefilled' do
      context 'when the dossier has a user' do
        let(:dossier) { build(:dossier, procedure: procedures.individual) }

        it { expect(orphan).to be_falsey }
      end

      context 'when the dossier does not have a user' do
        let(:dossier) { build(:dossier, user: nil, procedure: procedures.individual) }

        it { expect(orphan).to be_falsey }
      end
    end
  end

  describe '#owned_by?' do
    subject(:owned_by) { dossier.owned_by?(user) }

    context 'when the dossier is orphan' do
      let(:dossier) { build(:dossier, user: nil, procedure: procedures.individual) }
      let(:user) { build(:user) }

      it { expect(owned_by).to be_falsey }
    end

    context 'when the given user is nil' do
      let(:dossier) { dossiers.brouillon }
      let(:user) { nil }

      it { expect(owned_by).to be_falsey }
    end

    context 'when the dossier has a user and it is not the given user' do
      let(:dossier) { dossiers.brouillon }
      let(:user) { users.instructeur }

      it { expect(owned_by).to be_falsey }
    end

    context 'when the dossier has a user and it is the given user' do
      let(:dossier) { dossiers.brouillon }
      let(:user) { users.usager }

      it { expect(owned_by).to be_truthy }
    end
  end

  describe '#sva_svr_decision_in_days' do
    let(:dossier) { dossiers.en_instruction.tap { it.update_columns(sva_svr_decision_on: 10.days.from_now) } }

    it { expect(dossier.sva_svr_decision_in_days).to eq 10 }
  end

  describe '#sva_svr_rule_applies?' do
    let(:procedure) { procedures.sva }
    let(:dated) { create(:dossier, :en_instruction, :with_individual, procedure:, sva_svr_decision_on: 10.days.from_now) }
    let(:undated) { create(:dossier, :en_instruction, :with_individual, procedure:) }

    it 'covers every dossier while the rule dates new ones' do
      expect(undated.sva_svr_rule_applies?).to be true
    end

    context 'once the rule is disabled' do
      before { procedure.update_column(:sva_svr, procedure.sva_svr.merge('disabled_at' => Time.current.iso8601)) }

      it 'only covers the dossiers it already dated' do
        expect(dated.sva_svr_rule_applies?).to be true
        expect(undated.sva_svr_rule_applies?).to be false
      end
    end
  end

  describe '#update_champs_timestamps' do
    let_it_be(:procedure) { create(:procedure, public_type_de_champs: [{}, { type: :piece_justificative }, { type: :piece_justificative, nature: 'titre_identite' }]) }
    let(:dossier) { create(:dossier, procedure:, brouillon_close_to_expiration_notice_sent_at: 10.days.ago) }
    let(:changed_champs) { dossier.champ_data.filter(&:text?) }

    subject { -> { dossier.update_champs_timestamps(changed_champs, Dossier::USER_BUFFER_STREAM) } }

    it do
      is_expected.to change(dossier, :last_champ_updated_at)
      is_expected.to change(dossier, :updated_at)
    end

    context 'when there is piece justificative' do
      let(:changed_champs) { dossier.champ_data.filter(&:piece_justificative?) }

      it do
        is_expected.to change(dossier, :last_champ_updated_at)
        is_expected.to change(dossier, :updated_at)
      end
    end

    context 'when there is titre identite' do
      let(:changed_champs) { dossier.champ_data.filter { it.piece_justificative? && it.titre_identite? } }

      it do
        is_expected.to change(dossier, :last_champ_updated_at)
        is_expected.to change(dossier, :updated_at)
      end
    end
  end

  describe '#never_touched_brouillon_expired' do
    let_it_be(:dossier) { travel_to(3.weeks.ago) { create(:dossier, :brouillon, last_champ_updated_at: nil) } }
    let_it_be(:dossier_2) { travel_to(1.week.ago) { create(:dossier, :brouillon, last_champ_updated_at: nil) } }
    let_it_be(:dossier_with_champ_updated) { travel_to(3.weeks.ago) { create(:dossier, :brouillon, last_champ_updated_at: 1.day.ago) } }

    let_it_be(:dossier_en_construction) { create(:dossier, :en_construction, last_champ_updated_at: nil) }

    subject { Dossier.never_touched_brouillon_expired }

    it do
      is_expected.to include(dossier)
      is_expected.not_to include(dossier_2, dossier_with_champ_updated, dossier_en_construction)
    end

    context 'when the dossier has been cloned' do
      let!(:cloned_dossier) { travel_to(3.weeks.ago) { dossier.clone } }
      let!(:cloned_dossier_2) { travel_to(3.weeks.ago) { dossier_with_champ_updated.clone } }

      it do
        is_expected.to include(dossier)
        is_expected.not_to include(cloned_dossier, cloned_dossier_2)
      end
    end

    context 'when the dossier has an etablissement' do
      let!(:dossier_with_etablissement) { travel_to(3.weeks.ago) { create(:dossier, :brouillon, last_champ_updated_at: nil, etablissement: create(:etablissement)) } }

      it { is_expected.not_to include(dossier_with_etablissement) }
    end

    context 'when the dossier has an individual' do
      let!(:dossier_with_individual) { travel_to(3.weeks.ago) { create(:dossier, :brouillon, last_champ_updated_at: nil, individual: create(:individual)) } }

      it { is_expected.not_to include(dossier_with_individual) }
    end
  end

  private

  def count_for_month(archivable_by_month, month)
    archivable_by_month.find { |date, _count| date.month == month }[1]
  end

  def create_dossier_for_month(procedure, year, month)
    travel_to(Time.zone.local(year, month, 5)) do
      create(:dossier, :accepte, :with_attestation_acceptation, procedure: procedure)
    end
  end

  def create_archived_dossier_for_month(procedure, year, month)
    travel_to(Time.zone.local(year, month, 5)) do
      create(:dossier, :accepte, :archived, :with_attestation_acceptation, procedure: procedure)
    end
  end

  describe '#generate_or_reuse_attestation_depot' do
    let(:dossier) { dossiers.en_construction }

    before { allow(WeasyprintService).to receive(:generate_pdf).and_return('%PDF-1.4 fake') }

    it 'keeps the generated pdf out of the antivirus queue' do
      dossier.generate_or_reuse_attestation_depot

      expect(dossier.attestation_depot_pdf.blob.virus_scanner.safe?).to be_truthy
    end
  end

  describe "#skip_user_notification_email?" do
    context "when the dossier is brouillon for a declarative procedure" do
      before { procedures.individual.update!(declarative_with_state: :en_instruction) }
      let(:dossier) { dossiers.brouillon }

      it "allows the email to be sent (bug fix  06/2026)" do
        expect(dossier.skip_user_notification_email?).to be false
      end
    end
  end

  describe 'FranceConnect+ identity' do
    let(:owner) { create(:user) }
    let(:procedure) { create(:procedure, :published, france_connect_plus_required: true) }
    let(:dossier) { create(:dossier, :en_construction, user: owner, procedure:) }

    def session_of(user, sub: nil, login_method: :france_connect_plus)
      fci = create(:france_connect_information, user:, france_connect_particulier_id: sub) if sub
      UserSession.new(sessionable: user, login_method:, france_connect_information: fci)
    end

    it 'binds the owner identity on its first FranceConnect+ session, then opens to it only' do
      dossier.bind_france_connect_plus!(session_of(owner, sub: 'owner_sub'))

      expect(dossier.reload.france_connect_plus_sub).to eq('owner_sub')
      expect(dossier.france_connect_plus_missing?(session_of(owner, sub: 'owner_sub'))).to be(false)
      expect(dossier.france_connect_plus_missing?(session_of(owner, sub: 'another_sub'))).to be(true)
      expect(dossier.france_connect_plus_missing?(session_of(owner, login_method: :password))).to be(true)
    end

    it 'keeps the identity a concurrent request bound first' do
      Dossier.find(dossier.id).bind_france_connect_plus!(session_of(owner, sub: 'first_sub'))

      dossier.bind_france_connect_plus!(session_of(owner, sub: 'second_sub'))

      expect(dossier.reload.france_connect_plus_sub).to eq('first_sub')
    end

    it 'is not bound by an invite, who needs a FranceConnect+ session of their own' do
      invite = create(:user)

      dossier.bind_france_connect_plus!(session_of(invite, sub: 'invite_sub'))

      expect(dossier.reload.france_connect_plus_sub).to be_nil
      expect(dossier.france_connect_plus_missing?(session_of(invite, sub: 'invite_sub'))).to be(false)
      expect(dossier.france_connect_plus_missing?(session_of(invite, login_method: :password))).to be(true)
    end

    it 'is not bound by a FranceConnect+ session without identity' do
      dossier.bind_france_connect_plus!(session_of(owner))

      expect(dossier.reload.france_connect_plus_sub).to be_nil
    end

    describe 'identity taken from FranceConnect+' do
      let(:procedure) { create(:procedure, :for_individual, :published, france_connect_plus_required: true, no_gender: false) }
      let(:dossier) { create(:dossier, :with_individual, :en_construction, user: owner, procedure:) }
      let(:fc_plus_session) { session_of(owner, sub: 'owner_sub') }

      before { fc_plus_session.france_connect_information.update!(given_name: 'Jeanne Marie', family_name: 'DUPONT', gender: 'female') }

      it 'replaces the identity typed before the binding, and tells the instructeurs following the dossier' do
        instructeur = create(:instructeur, groupe_instructeurs: [dossier.groupe_instructeur])
        instructeur.follow(dossier)

        freeze_time do
          dossier.bind_france_connect_plus!(fc_plus_session)

          expect(dossier.reload.individual).to have_attributes(prenom: 'Jeanne Marie', nom: 'DUPONT', gender: Individual::GENDER_FEMALE)
          expect(dossier).to have_attributes(identity_updated_at: Time.current, updated_at: Time.current)
          expect(DossierNotification.where(dossier:, instructeur:, notification_type: :dossier_modifie)).to exist
        end
      end

      it 'replaces the mandataire, not the beneficiary, of a dossier for someone else' do
        dossier.update!(for_tiers: true, mandataire_first_name: 'Paul', mandataire_last_name: 'MARTIN')

        dossier.bind_france_connect_plus!(fc_plus_session)

        dossier.reload
        expect(dossier).to have_attributes(mandataire_first_name: 'Jeanne Marie', mandataire_last_name: 'DUPONT')
        expect(dossier.individual).to have_attributes(prenom: 'Xavier', nom: 'Julien')
      end

      it 'keeps the identity when a concurrent request bound the dossier first' do
        Dossier.where(id: dossier.id).update_all(france_connect_plus_sub: 'first_sub')

        dossier.bind_france_connect_plus!(fc_plus_session)

        expect(dossier.reload.individual).to have_attributes(prenom: 'Xavier', nom: 'Julien')
        expect(dossier.identity_updated_at).to be_nil
      end

      it 'leaves the civility alone when FranceConnect+ does not give one, or the procedure does not ask for it' do
        dossier.individual.update!(gender: Individual::GENDER_FEMALE)
        fc_plus_session.france_connect_information.update!(gender: nil)
        dossier.bind_france_connect_plus!(fc_plus_session)
        expect(dossier.reload.individual).to have_attributes(nom: 'DUPONT', gender: Individual::GENDER_FEMALE)

        other = create(:dossier, :with_individual, :en_construction, user: owner, procedure: create(:procedure, :for_individual, :published, france_connect_plus_required: true))
        other.individual.update!(gender: nil)
        other.bind_france_connect_plus!(session_of(owner, sub: 'owner_sub'))
        expect(other.reload.individual).to have_attributes(nom: 'DUBOIS', gender: nil)
      end

      it 'leaves a brouillon to its identity step, where the usager first says whom they apply for' do
        brouillon = create(:dossier, :with_individual, :brouillon, user: owner, procedure:)

        brouillon.bind_france_connect_plus!(fc_plus_session)

        expect(brouillon.reload.france_connect_plus_sub).to eq('owner_sub')
        expect(brouillon.individual).to have_attributes(prenom: 'Xavier', nom: 'Julien')
        expect(brouillon.identity_updated_at).to be_nil

        brouillon.update_columns(france_connect_plus_sub: nil, identity_updated_at: 1.day.ago)
        brouillon.bind_france_connect_plus!(fc_plus_session)

        expect(brouillon.reload.individual).to have_attributes(prenom: 'Jeanne Marie', nom: 'DUPONT')
      end

      it 'keeps the identity of a dossier put under review since the request loaded it' do
        Dossier.where(id: dossier.id).update_all(state: Dossier.states.fetch(:en_instruction))

        dossier.bind_france_connect_plus!(fc_plus_session)

        expect(dossier.reload.france_connect_plus_sub).to eq('owner_sub')
        expect(dossier.individual).to have_attributes(prenom: 'Xavier', nom: 'Julien')
      end

      it 'keeps the identity the administration examines once the dossier is under review' do
        dossier.passer_en_instruction!(instructeur: create(:instructeur))

        dossier.bind_france_connect_plus!(fc_plus_session)

        expect(dossier.reload.france_connect_plus_sub).to eq('owner_sub')
        expect(dossier.individual).to have_attributes(prenom: 'Xavier', nom: 'Julien')
      end
    end

    it 'keeps a dossier on the draft revision of a published procedure closed' do
      test_dossier = create(:dossier, :brouillon, user: owner, procedure:, revision: procedure.draft_revision)

      expect(test_dossier.france_connect_plus_missing?(session_of(owner, login_method: :password))).to be(true)
    end

    it 'leaves the test dossiers of a procedure not published yet open to any session' do
      test_dossier = create(:dossier, :brouillon, user: owner, procedure: create(:procedure, france_connect_plus_required: true))

      expect(test_dossier.france_connect_plus_missing?(session_of(owner, login_method: :password))).to be(false)
    end

    it 'finds in SQL the dossiers the session may not reach' do
      dossier.update!(france_connect_plus_sub: 'owner_sub')
      test_dossier = create(:dossier, :brouillon, user: owner, procedure: create(:procedure, france_connect_plus_required: true))
      dossiers = Dossier.where(id: [dossier, test_dossier])

      expect(dossiers.unreachable_from_session(session_of(owner, login_method: :password))).to contain_exactly(dossier)
      expect(dossiers.unreachable_from_session(session_of(owner, sub: 'another_sub'))).to contain_exactly(dossier)
      expect(dossiers.unreachable_from_session(session_of(owner, sub: 'owner_sub'))).to be_empty

      expect(dossiers.reachable_from_session(session_of(owner, login_method: :password))).to contain_exactly(test_dossier)
      expect(dossiers.reachable_from_session(session_of(owner, sub: 'owner_sub'))).to contain_exactly(dossier, test_dossier)
    end
  end
end
