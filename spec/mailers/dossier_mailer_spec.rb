# frozen_string_literal: true

RSpec.describe DossierMailer, type: :mailer do
  let(:to_email) { 'instructeur@exemple.gouv.fr' }

  describe '.notify_new_draft' do
    let(:user) { create(:user) }
    let(:dossier) { create(:dossier, procedure: create(:simple_procedure, :with_auto_archive), user:) }

    subject { described_class.with(dossier:).notify_new_draft }

    it 'includes the correct subject, body content and contact informations' do
      aggregate_failures(true) do
        expect(subject.subject).to include("brouillon")
        expect(subject.subject).to include(dossier.procedure.libelle)
        expect(subject.body).to include(dossier.procedure.libelle)
        expect(subject.body).to include(dossier_url(dossier))
        expect(subject.body).to include("Vous pouvez déposer votre dossier jusqu’au")
        expect(subject.body).to include("heure de")
        expect(subject.from.first).to eq(Mail::Address.new(NO_REPLY_EMAIL).address)
        expect(subject.body).to include('ne pas répondre')
      end
    end

    it 'when dossier is hidden, it does not send the email' do
      dossier.hide_and_keep_track!(user, :user_request)
      expect(subject.subject).to be_nil
    end

    context 'when the service gives a contact link and no email' do
      before { dossier.procedure.service.update!(email: nil, contact_link: 'https://example.gouv.fr/contact') }

      it 'shows the contact link once' do
        expect(subject.body.to_s.scan('https://example.gouv.fr/contact').size).to eq(1)
      end
    end

    context 'when dossier is not brouillon anymore' do
      let(:dossier) { create(:dossier, :en_construction, user:) }

      it 'does not send the email' do
        expect(subject.subject).to be_nil
      end
    end
  end

  describe '.notify_new_answer with dossier brouillon' do
    let(:service) { build(:service) }
    let(:procedure) { create(:simple_procedure, service: service) }
    let(:dossier) { create(:dossier, procedure: procedure) }
    let(:commentaire) { create(:commentaire, dossier: dossier, instructeur: instructeurs.default) }
    subject { described_class.with(commentaire: commentaire).notify_new_answer }

    it 'checks email subject and body for correct inclusions, exclusions and contact informations' do
      aggregate_failures(true) do
        expect(subject.subject).to include("Nouveau message")
        expect(subject.subject).to include(dossier.id.to_s)
        expect(subject.body).to include(dossier.procedure.service.email)
        expect(subject.body).not_to include(messagerie_dossier_url(dossier))
        expect(subject.from.first).to eq(Mail::Address.new(NO_REPLY_EMAIL).address)
        expect(subject.body).to include('ne pas répondre')
      end
    end

    context 'when there is no associated service' do
      let(:service) { nil }
      it { expect { subject }.not_to raise_error }
    end
  end

  describe '.notify_new_answer with dossier en construction' do
    let(:dossier) { create(:dossier, :en_construction, procedure: procedures.individual) }
    let(:commentaire) { create(:commentaire, dossier: dossier) }

    subject { described_class.with(commentaire: commentaire).notify_new_answer }

    it 'checks email subject and body for correct inclusions and contact informations' do
      aggregate_failures(true) do
        expect(subject.subject).to include("Nouveau message")
        expect(subject.subject).to include(dossier.id.to_s)
        expect(subject.body).to include(messagerie_dossier_url(dossier))
        expect(subject.from.first).to eq(Mail::Address.new(NO_REPLY_EMAIL).address)
        expect(subject.body).to include('ne pas répondre')
      end
    end
  end

  describe '.notify_new_answer with commentaire discarded' do
    let(:dossier) { create(:dossier, procedure: procedures.individual) }
    let(:commentaire) { create(:commentaire, dossier: dossier, instructeur: instructeurs.default, discarded_at: 2.minutes.ago) }

    subject { described_class.with(commentaire: commentaire).notify_new_answer }

    it { expect(subject.perform_deliveries).to be_falsy }
  end

  describe '.notify_new_answer when the usager deleted their account after the message' do
    let(:dossier) { dossiers.en_construction }
    let(:commentaire) { create(:commentaire, dossier:) }

    before do
      commentaire
      dossier.update_columns(user_id: nil, deleted_user_email_never_send: dossier.user.email)
    end

    subject { described_class.with(commentaire:).notify_new_answer }

    it { expect { subject.deliver_now }.not_to change(ActionMailer::Base.deliveries, :count) }
  end

  describe '.notify_new_answer with dossier brouillon on a declarative procedure' do
    let(:procedure) { create(:simple_procedure, declarative_with_state: 'en_instruction') }
    let(:dossier) { create(:dossier, :brouillon, procedure:) }
    let(:commentaire) { create(:commentaire, dossier:, instructeur: instructeurs.default) }

    subject { described_class.with(commentaire:).notify_new_answer }

    it 'delivers the email (bug fix  06/2026)' do
      expect(subject.perform_deliveries).to be_truthy
    end
  end

  describe '.notify_new_dossier_depose_to_instructeur' do
    it "renders in the locale of the instructeur's account" do
      instructeurs.default.user.update!(locale: 'en')
      mail = DossierMailer.notify_new_dossier_depose_to_instructeur(dossiers.en_construction, instructeurs.default.email)
      expect(mail.body).to include('Dear Sir or Madam')
    end
  end

  describe '.notify_new_commentaire_to_instructeur' do
    let(:dossier) { dossiers.en_construction }

    subject { described_class.notify_new_commentaire_to_instructeur(dossier, to_email) }

    it 'links to the messagerie of the dossier' do
      expect(subject.body).to include(dossier.procedure.libelle)
      expect(subject.body).to include("Messagerie du dossier n° #{dossier.id}")
      expect(subject.body).to include(messagerie_instructeur_dossier_url(procedure_id: dossier.procedure.id, dossier_id: dossier.id))
    end
  end

  describe '.notify_new_avis_to_instructeur' do
    let(:pending_avis) { avis.pending }

    subject { described_class.notify_new_avis_to_instructeur(pending_avis, to_email) }

    it 'links to the dossier' do
      expect(subject.body).to include(pending_avis.dossier.procedure.libelle)
      expect(subject.body).to include("Voir le dossier n° #{pending_avis.dossier.id}")
      expect(subject.body).to include(instructeur_dossier_url(pending_avis.procedure, pending_avis.dossier))
    end
  end

  describe '.notify_brouillon_not_submitted' do
    let(:dossier) { create(:dossier, procedure: create(:simple_procedure, :with_auto_archive)) }

    subject { described_class.notify_brouillon_not_submitted(dossier) }

    it 'asks to submit the dossier before the deadline' do
      expect(subject.body).to include("Le dossier n° #{dossier.id} pour la démarche")
      expect(subject.body).to include(dossier.procedure.libelle)
      expect(subject.body).to include("limite de dépôt des dossiers")
      expect(subject.body).to include(dossier_url(dossier))
    end

    it 'names the submit button as it reads in English' do
      dossier.user.update!(locale: 'en')
      expect(subject.body).to include('‘Submit the application’')
    end
  end

  describe '.notify_en_construction_deletion_to_administration' do
    let(:hidden_dossier) { build(:dossier) }

    subject { described_class.notify_en_construction_deletion_to_administration(hidden_dossier, to_email) }

    it 'verifies subject and body content for deletion notification' do
      expect(subject.subject).to eq("Le dossier n° #{hidden_dossier.id} a été supprimé à la demande de l’usager")
      expect(subject.body).to include("À la demande de l’usager")
      expect(subject.body).to include(hidden_dossier.id)
      expect(subject.body).to include(hidden_dossier.procedure.libelle)
    end
  end

  describe '.notify_brouillon_near_deletion' do
    let(:dossier) { create(:dossier) }

    subject { described_class.notify_brouillon_near_deletion([dossier], dossier.user.email) }

    it 'checks email body for correct inclusions regarding brouillon nearing deletion' do
      expect(subject.body).to include("n° #{dossier.id} ")
      expect(subject.body).to include(dossier.procedure.libelle)
      expect(subject.body).to include(I18n.l(Expired::REMAINING_WEEKS_BEFORE_EXPIRATION.weeks.from_now.to_date, format: :long).to_s)
    end
  end

  describe '.notify_brouillon_deletion' do
    let(:dossier) { create(:dossier) }

    subject { described_class.notify_brouillon_deletion([dossier.hash_for_deletion_mail], dossier.user.email) }

    it 'verifies subject and body content for brouillon deletion notification' do
      expect(subject.subject).to eq("Un dossier en brouillon a été supprimé")
      expect(subject.body).to include("n° #{dossier.id}")
      expect(subject.body).to include(dossier.procedure.libelle)
      expect(subject.body).to include(commencer_url(dossier.procedure.path))
    end

    it "renders in the recipient's locale" do
      dossier.user.update!(locale: 'en')
      expect(subject.subject).to eq("A draft application has been deleted")
    end
  end

  describe '.notify_automatic_deletion_to_user' do
    describe 'en_construction' do
      let(:hidden_dossier) { create(:dossier, :en_construction, hidden_by_expired_at: Time.zone.now, hidden_by_reason: 'expired') }

      subject { described_class.notify_automatic_deletion_to_user([hidden_dossier], hidden_dossier.user.email) }

      it 'checks email subject, to, and body for correct inclusions and exclusions for en_construction status' do
        expect(subject.to).to eq([hidden_dossier.user.email])
        expect(subject.subject).to eq("Un dossier de votre compte a été mis à la corbeille")
        expect(subject.body).to include("N° #{hidden_dossier.id} ")
        expect(subject.body).to include(hidden_dossier.procedure.libelle)
        expect(subject.body).to include(I18n.l(Dossier::REMAINING_WEEKS_BEFORE_DELETION.weeks.from_now.to_date, format: :long).to_s)
      end
    end

    describe 'termine' do
      let(:hidden_dossier) { create(:dossier, :accepte, hidden_by_expired_at: Time.zone.now, hidden_by_reason: 'expired') }

      subject { described_class.notify_automatic_deletion_to_user([hidden_dossier], hidden_dossier.user.email) }

      it 'checks email subject, to, and body for correct inclusions and exclusions for termine status' do
        expect(subject.to).to eq([hidden_dossier.user.email])
        expect(subject.subject).to eq("Un dossier de votre compte a été mis à la corbeille")
        expect(subject.body).to include("N° #{hidden_dossier.id} ")
        expect(subject.body).to include(hidden_dossier.procedure.libelle)
        expect(subject.body).to include(I18n.l(Dossier::REMAINING_WEEKS_BEFORE_DELETION.weeks.from_now.to_date, format: :long).to_s)
        expect(subject.body).to include("depuis la page")
        expect(subject.body).to include(">Corbeille</a>")
        expect(subject.body).to include("/corbeille")
      end
    end

    describe 'multiple' do
      let(:hidden_dossiers) { create_list(:dossier, 2, :accepte, hidden_by_expired_at: Time.zone.now, hidden_by_reason: 'expired') }

      subject { described_class.notify_automatic_deletion_to_user(hidden_dossiers, hidden_dossiers.first.user.email) }

      it 'uses the grouped wording with "mis" and links to the Corbeille page' do
        expect(subject.subject).to eq("Des dossiers de votre compte ont été mis à la corbeille")
        expect(subject.body).to include("ont été mis à la corbeille")
        expect(subject.body).to include("Vous pouvez encore retrouver ces dossiers")
        expect(subject.body).to include(">Corbeille</a>")
      end
    end
  end

  describe 'notify_automatic_deletion_for_tiers' do
    let!(:dossier_for_tiers) { create(:dossier, :accepte, :for_tiers_with_notification, hidden_by_expired_at: Time.zone.now, hidden_by_reason: 'expired') }

    subject { described_class.notify_automatic_deletion_for_tiers([dossier_for_tiers], dossier_for_tiers.individual.email) }

    it 'verifies email subject, to, and body for correct inclusions for a for_tiers dossier' do
      expect(subject.to).to eq([dossier_for_tiers.individual.email])
      expect(subject.subject).to eq("Votre dossier rempli par le mandataire #{dossier_for_tiers.mandataire_first_name} #{dossier_for_tiers.mandataire_last_name} en votre nom a été mis à la corbeille")
      expect(subject.body).to include("N° #{dossier_for_tiers.id} ")
      expect(subject.body).to include(dossier_for_tiers.procedure.libelle)
      expect(subject.body).to include(dossier_for_tiers.user.email)
      expect(subject.body).to include(I18n.l(Dossier::REMAINING_WEEKS_BEFORE_DELETION.weeks.from_now.to_date, format: :long).to_s)
    end

    context 'with multiple dossiers' do
      let!(:other_dossier_for_tiers) { create(:dossier, :accepte, :for_tiers_with_notification, hidden_by_expired_at: Time.zone.now, hidden_by_reason: 'expired') }

      subject { described_class.notify_automatic_deletion_for_tiers([dossier_for_tiers, other_dossier_for_tiers], dossier_for_tiers.individual.email) }

      it 'uses the grouped wording with "mis"' do
        expect(subject.subject).to eq("Des dossiers remplis par des mandataires en votre nom ont été mis à la corbeille")
      end
    end
  end

  describe '.notify_automatic_deletion_to_administration' do
    let(:procedure) { create(:procedure, libelle: 'Subvention') }
    let(:hidden_dossiers) { create_list(:dossier, 2, :accepte, procedure:, hidden_by_expired_at: Time.zone.now, hidden_by_reason: 'expired') }

    subject { described_class.notify_automatic_deletion_to_administration(hidden_dossiers.map(&:id), to_email) }

    it 'lists each dossier with its procedure, up to as many as the mail lists' do
      stub_const("#{described_class}::ADMINISTRATION_MAIL_MAX_DOSSIERS", 2)

      expect(subject.subject).to eq("Des dossiers ont été mis à la corbeille")
      expect(subject.body).to include("n° #{hidden_dossiers.first.id} (Subvention)")
      expect(subject.body).to include("n° #{hidden_dossiers.second.id} (Subvention)")
      expect(subject.body).to include(I18n.l(Dossier::REMAINING_WEEKS_BEFORE_DELETION.weeks.from_now.to_date, format: :long).to_s)
    end

    context 'with more dossiers than the mail lists' do
      before { stub_const("#{described_class}::ADMINISTRATION_MAIL_MAX_DOSSIERS", 1) }

      it 'counts the dossiers of each procedure and links to its trash' do
        expect(subject.body).to include("Subvention (démarche n° #{procedure.id})")
        expect(subject.body).to include(%(<a href="#{instructeur_procedure_url(procedure, statut: 'supprimes')}">2 dossiers</a>))
        expect(subject.body).not_to include("n° #{hidden_dossiers.first.id}")
      end
    end
  end

  describe '.notify_near_deletion_to_administration' do
    let(:procedure) { create(:procedure, libelle: 'Subvention') }
    let(:dossiers) { [create(:dossier, :accepte, procedure:)] }

    subject { described_class.notify_near_deletion_to_administration(dossiers.map(&:id), to_email) }

    it 'links to each dossier and its PDF' do
      dossier = dossiers.first

      expect(subject.subject).to eq("Un dossier traité va bientôt être supprimé")
      expect(subject.body).to include(%(<a href="#{instructeur_dossier_url(procedure, dossier)}">N° #{dossier.id} (Subvention)</a>))
      expect(subject.body).to include(%(<a href="#{instructeur_dossier_url(procedure, dossier, format: :pdf)}">PDF</a>))
      expect(subject.body).to include(I18n.l(Expired::REMAINING_WEEKS_BEFORE_EXPIRATION.weeks.from_now.to_date, format: :long).to_s)
    end

    context 'with more dossiers and procedures than the mail lists' do
      let(:other_procedure) { create(:procedure, libelle: 'Permis') }
      let(:dossiers) { create_list(:dossier, 2, :accepte, procedure:) + [create(:dossier, :accepte, procedure: other_procedure)] }

      before { stub_const("#{described_class}::ADMINISTRATION_MAIL_MAX_DOSSIERS", 1) }

      it 'counts the dossiers of each procedure and links to its expirant tab' do
        expect(subject.subject).to eq("Des dossiers traités vont bientôt être supprimés")
        expect(subject.body.to_s).to match(/Subvention \(démarche n° #{procedure.id}\).*Permis \(démarche n° #{other_procedure.id}\)/m)
        expect(subject.body).to include(%(<a href="#{instructeur_procedure_url(procedure, statut: 'expirant')}">2 dossiers</a>))
        expect(subject.body).to include(%(<a href="#{instructeur_procedure_url(other_procedure, statut: 'expirant')}">1 dossier</a>))
      end
    end
  end

  describe '.notify_near_deletion_to_user' do
    describe 'termine' do
      let(:dossier) { create(:dossier, :accepte) }

      subject { described_class.notify_near_deletion_to_user([dossier], dossier.user.email) }

      it 'checks email subject, to, and body for correct inclusions for termine status' do
        expect(subject.to).to eq([dossier.user.email])
        expect(subject.subject).to eq("Un dossier traité va bientôt être supprimé")
        expect(subject.body).to include("N° #{dossier.id} ")
        expect(subject.body).to include(dossier.procedure.libelle)
        expect(subject.body).to include("Votre compte reste activé")
        expect(subject.body).to include("PDF")
        expect(subject.body).to include(I18n.l(Expired::REMAINING_WEEKS_BEFORE_EXPIRATION.weeks.from_now.to_date, format: :long).to_s)
        expect(subject.body).to include("Expire bientôt")
        expect(subject.body).to include(">mes dossiers</a>")
      end
    end

    describe 'multiple termines' do
      let(:dossiers) { create_list(:dossier, 3, :accepte) }

      subject { described_class.notify_near_deletion_to_user(dossiers, dossiers[0].user.email) }

      it 'verifies email subject and body contain correct dossier numbers for multiple termine status' do
        expect(subject.subject).to eq("Des dossiers traités vont bientôt être supprimés")
        expect(subject.body).to include("retrouver tous vos dossiers expirants")
        expect(subject.body).to include("Expire bientôt")
        dossiers.each do |dossier|
          expect(subject.body).to include("N° #{dossier.id} ")
        end
      end
    end
  end

  describe 'notify_near_deletion_for_tiers' do
    let!(:dossier_for_tiers) { create(:dossier, :accepte, :for_tiers_with_notification) }

    subject { described_class.notify_near_deletion_for_tiers([dossier_for_tiers], dossier_for_tiers.individual.email) }

    it 'verifies email subject, to, and body for correct inclusions for a for_tiers dossier' do
      expect(subject.to).to eq([dossier_for_tiers.individual.email])
      expect(subject.subject).to eq("Votre dossier rempli par le mandataire #{dossier_for_tiers.mandataire_first_name} #{dossier_for_tiers.mandataire_last_name} en votre nom va bientôt être supprimé")
      expect(subject.body).to include("N° #{dossier_for_tiers.id} ")
      expect(subject.body).to include(dossier_for_tiers.procedure.libelle)
      expect(subject.body).to include(dossier_for_tiers.user.email)
      expect(subject.body).to include(I18n.l(Expired::REMAINING_WEEKS_BEFORE_EXPIRATION.weeks.from_now.to_date, format: :long).to_s)
    end

    it "renders in the locale of the beneficiary's account" do
      create(:user, email: dossier_for_tiers.individual.email, locale: 'en')
      expect(subject.subject).to eq("Your application filled in on your behalf by the representative John Doe will soon be deleted")
      expect(subject.body).to include("For more information, please contact")
    end
  end

  describe '.notify_groupe_instructeur_changed_to_instructeur' do
    let(:dossier) { create(:dossier) }
    let(:instructeur) { create(:instructeur) }

    subject { described_class.notify_groupe_instructeur_changed(instructeur, dossier) }

    it 'verifies subject and body content for groupe instructeur change notification' do
      expect(subject.subject).to eq("Le dossier n° #{dossier.id} a changé de groupe d’instructeurs")
      expect(subject.body).to include("n° #{dossier.id}")
      expect(subject.body).to include(dossier.procedure.libelle)
      expect(subject.body).to include("plus accès à ce dossier.")
    end
  end

  describe '.notify_pending_correction' do
    let(:procedure) { create(:procedure) }
    let(:dossier) { create(:dossier, :en_construction, procedure:, sva_svr_decision_on:) }
    let(:sva_svr_decision_on) { nil }
    let(:reason) { :incorrect }
    let(:commentaire) { create(:commentaire, dossier:) }

    subject {
      dossier.flag_as_pending_correction!(commentaire, reason)
      described_class.with(commentaire:).notify_pending_correction
    }

    context 'reason is incorrect' do
      it 'checks email subject and body for corrections without Silence Vaut Accord' do
        expect(subject.subject).to eq("Vous devez corriger votre dossier n° #{dossier.id} « #{dossier.procedure.libelle} »")
        expect(subject.body).to include("apporter des corrections")
        expect(subject.body).not_to include("Silence")
      end
    end

    context 'reason is complement' do
      let(:reason) { :complement }

      it 'asks to complete the dossier and links to its edition' do
        expect(subject.subject).to eq("Vous devez compléter votre dossier n°\u00A0#{dossier.id} «\u00A0#{dossier.procedure.libelle}\u00A0»")
        expect(subject.body).to include("un instructeur vous demande de compléter")
        expect(subject.body).to include("Rendez-vous sur le site pour le modifier.")
        expect(subject.body).to include("Modifier le dossier", modifier_dossier_url(dossier))
        expect(subject.body).not_to include("Ouvrir la messagerie")
        expect(subject.body).not_to include("translation missing")
      end
    end

    context 'when the usager deleted their account after the message' do
      before do
        commentaire
        dossier.update_columns(user_id: nil, deleted_user_email_never_send: dossier.user.email)
      end

      it { expect { subject.deliver_now }.not_to change(ActionMailer::Base.deliveries, :count) }
    end

    context 'sva with reason is incorrect' do
      let(:sva_svr_decision_on) { Date.tomorrow }
      let(:procedure) { create(:procedure, :sva) }

      it 'includes Silence Vaut Accord and mentions suspension for incorrect reason' do
        expect(subject.subject).to eq("Vous devez corriger votre dossier n° #{dossier.id} « #{dossier.procedure.libelle} »")
        expect(subject.body).to include("apporter des corrections")
        expect(subject.body).to include("Silence Vaut Accord")
        expect(subject.body).to include("suspendu")
      end
    end

    context 'sva with reason is incomplete' do
      let(:sva_svr_decision_on) { Date.tomorrow }
      let(:reason) { :incomplete }
      let(:procedure) { create(:procedure, :sva) }

      it 'mentions the need to complete the dossier and includes Silence Vaut Accord with reset message' do
        expect(subject.subject).to eq("Vous devez compléter votre dossier n°\u00A0#{dossier.id} «\u00A0#{dossier.procedure.libelle}\u00A0»")
        expect(subject.body).to include("compléter")
        expect(subject.body).to include("Silence Vaut Accord")
        expect(subject.body).to include("réinitialisé")
      end
    end

    context 'reason is outdated' do
      let(:reason) { :outdated }

      it 'asks to update the dossier' do
        expect(subject.subject).to eq("Vous devez mettre à jour votre dossier n°\u00A0#{dossier.id} «\u00A0#{dossier.procedure.libelle}\u00A0»")
        expect(subject.body).to include("Afin de poursuivre son instruction, <strong>un instructeur vous demande de mettre à jour</strong> votre dossier n° #{dossier.id} de la démarche « #{dossier.procedure.libelle} ».")
        expect(subject.body).not_to include("translation missing")
      end
    end

    context 'sva with reason is outdated' do
      let(:sva_svr_decision_on) { Date.tomorrow }
      let(:reason) { :outdated }
      let(:procedure) { create(:procedure, :sva) }

      it 'mentions the suspension until the updated dossier is submitted' do
        expect(subject.body).to include("Dans le cadre du principe du « Silence Vaut Accord », le délai d’instruction est suspendu jusqu’à ce que vous déposiez votre dossier mis à jour.")
        expect(subject.body).not_to include("translation missing")
      end
    end

    context 'svr with reason is incomplete' do
      let(:sva_svr_decision_on) { Date.tomorrow }
      let(:reason) { :incomplete }
      let(:procedure) { create(:procedure, :svr) }

      it 'mentions the need to complete the dossier and includes Silence Vaut Rejet with reset message' do
        expect(subject.body).to include("compléter")
        expect(subject.body).to include("Silence Vaut Rejet")
        expect(subject.body).to include("réinitialisé")
      end
    end

    context 'sva reverted to disabled while still in brouillon, after a dossier already carries a decision date' do
      let(:sva_svr_decision_on) { Date.tomorrow }
      let(:procedure) { create(:procedure, :sva) }

      before { procedure.update!(sva_svr: procedure.sva_svr.merge('decision' => 'disabled')) }

      it 'does not name a rule the procedure no longer carries' do
        expect(subject.body).not_to include("Silence")
      end
    end
  end

  describe '.notify_dossier_modifie_par_instructeur' do
    let(:dossier) { dossiers.en_construction }
    let(:commentaire) { commentaires.from_instructeur }

    subject { described_class.with(commentaire:).notify_dossier_modifie_par_instructeur }

    it 'tells the usager that an instructeur edited the dossier' do
      expect(subject.subject).to eq("Votre dossier n° #{dossier.id} a été modifié par un instructeur (#{dossier.procedure.libelle})")
      expect(subject.body).to include('un instructeur a apporté des modifications')
      expect(subject.body).to include('Ouvrir la messagerie')
    end
  end

  describe 'notify_transfer' do
    let(:user) { create(:user) }
    let(:user_2) { create(:user) }
    let(:procedure) { create(:procedure) }
    let(:dossier_transfer) { create(:dossier_transfer) }
    let!(:dossier) { create(:dossier, user: user, transfer: dossier_transfer, procedure: procedure) }

    subject { described_class.with(dossier_transfer: dossier_transfer).notify_transfer }

    context 'when it is a transfer of one dossier' do
      it 'includes relevant details about the single dossier transfer offer' do
        expect(subject.subject).to include("Vous avez une proposition de transfert en attente")
        expect(subject.body).to include("#{user.email} vous adresse une proposition de transfert pour le dossier n° #{dossier.id} sur la démarche")
        expect(subject.body).to include(procedure.libelle.to_s)
      end
    end

    context 'when user was not validated' do
      let(:user) { create(:user, email_verified_at: nil) }

      it { expect(subject['BYPASS_UNVERIFIED_MAIL_PROTECTION']).to be_present }
    end

    context 'when the user has already an account' do
      before do
        dossier_transfer.update!(email: user_2.email)
      end
      it 'includes a direct URL to transfers' do
        expect(subject.body).to include('Pour accepter ou refuser la proposition, vous devez vous connecter sur')
        expect(subject.body).to include(transferts_url)
      end
    end

    context 'when the user has no account' do
      it 'includes a URL to create one' do
        expect(subject.body).to include('Pour accepter ou refuser la proposition, vous devez avoir un compte :')
        expect(subject.body).to include(new_user_registration_url)
      end
    end

    context 'when it is a transfer of multiple dossiers' do
      let!(:dossier2) { create(:dossier, user: user, transfer: dossier_transfer, procedure: procedure) }
      it 'includes a summary of multiple dossiers transfer offer' do
        expect(subject.subject).to include("Vous avez une proposition de transfert en attente")
        expect(subject.body).to include("#{user.email} vous adresse une proposition de transfert pour 2 dossiers.")
      end
    end

    context 'when it is a transfer of one dossier from super admin' do
      before do
        dossier_transfer.update!(from_support: true)
      end

      it 'includes details indicating the transfer offer is from support' do
        expect(subject.subject).to include("Vous avez une proposition de transfert en attente")
        expect(subject.body).to include("Le support technique vous adresse une proposition de transfert")
      end
    end

    context 'when dossiers have been dissociated from transfer' do
      before do
        dossier.update!(transfer: nil)
        dossier_transfer.reload
      end

      it 'does not send an email' do
        expect { subject.perform_now }.not_to raise_error
      end
    end
  end

  describe '.notify_owner_for_changes' do
    let(:owner) { create(:user) }
    let(:invite) { create(:user) }
    let(:procedure) { create(:procedure) }
    let(:dossier) { create(:dossier, user: owner, procedure: procedure) }

    subject do
      described_class.notify_owner_for_changes(dossier, invite)
    end

    it 'sends email to owner with correct subject, body content and contact informations' do
      aggregate_failures(true) do
        expect(subject.to).to eq([owner.email])
        expect(subject.subject).to include("modifié")
        expect(subject.subject).to include(dossier.id.to_s)
        expect(subject.body).to include(invite.email)
        expect(subject.body).to include(dossier_url(dossier))
        expect(subject.body).to include("modifications")
        expect(subject.from.first).to eq(Mail::Address.new(NO_REPLY_EMAIL).address)
        expect(subject.body).to include('ne pas répondre')
      end
    end
  end
end
