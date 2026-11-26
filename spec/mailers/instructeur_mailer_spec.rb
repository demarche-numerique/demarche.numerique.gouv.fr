# frozen_string_literal: true

RSpec.describe InstructeurMailer, type: :mailer do
  describe '#send_dossier' do
    let(:sender) { create(:instructeur) }
    let(:recipient) { create(:instructeur) }
    let(:dossier) { create(:dossier) }
    subject { described_class.send_dossier(sender, dossier, recipient) }

    it 'links to the dossier' do
      expect(subject.subject).to eq("#{sender.email} vous a envoyé le dossier n°\u00A0#{dossier.id}")
      expect(subject.body).to include("#{sender.email} vous a envoyé le dossier n°\u00A0#{dossier.id}")
      expect(subject.body).to have_link(href: instructeur_dossier_url(dossier.procedure, dossier))
    end

    it "renders the body in the recipient's locale" do
      recipient.user.update!(locale: 'en')
      expect(subject.subject).to eq("#{sender.email} sent you application no. #{dossier.id}")
      expect(subject.body).to include("#{sender.email} sent you application no. #{dossier.id}")
    end

    context 'when perform_later is called' do
      let(:custom_queue) { 'default' }

      it 'enqueues email is custom queue for non critical delivery' do
        expect { subject.deliver_later }.to have_enqueued_job(PriorizedMailDeliveryJob).on_queue(custom_queue)
      end
    end
  end

  describe '#send_login_token' do
    let(:user) { create(:instructeur) }
    let(:token) { SecureRandom.hex }
    subject { described_class.send_login_token(user, token) }

    it { expect(subject[BalancerDeliveryMethod::BYPASS_UNVERIFIED_MAIL_PROTECTION]).to be_present }

    it "renders the body in the instructeur's locale" do
      user.user.update!(locale: 'en')
      expect(subject.body).to include('valid for one week')
    end

    it 'falls back to the request locale when the instructeur has none' do
      expect(I18n.with_locale(:en) { described_class.send_login_token(user, token).body }).to include('valid for one week')
    end

    context 'without SafeMailer configured' do
      it { expect(subject[BalancerDeliveryMethod::FORCE_DELIVERY_METHOD_HEADER]&.value).to eq(nil) }
    end

    context 'with SafeMailer configured' do
      let(:forced_delivery_method) { :kikoo }
      before { allow(SafeMailer).to receive(:forced_delivery_method).and_return(forced_delivery_method) }
      it { expect(subject[BalancerDeliveryMethod::FORCE_DELIVERY_METHOD_HEADER]&.value).to eq(forced_delivery_method.to_s) }
    end

    context 'when perform_later is called' do
      it 'enqueues email in default queue for high priority delivery' do
        expect { subject.deliver_later }.to have_enqueued_job.on_queue(Rails.application.config.action_mailer.deliver_later_queue_name)
      end
    end

    context 'without given host' do
      let(:host) { ApplicationHelper::APP_HOST }

      subject { described_class.send_login_token(user, token) }

      it { expect(subject.body).to include(ApplicationHelper::APP_HOST) }
    end
  end

  describe '#trusted_device_token_renewal' do
    let(:user) { create(:instructeur) }
    let(:token) { SecureRandom.hex }
    subject { described_class.trusted_device_token_renewal(user, token, 1.week.from_now) }

    it { expect(subject[BalancerDeliveryMethod::BYPASS_UNVERIFIED_MAIL_PROTECTION]).not_to be_present }

    it 'states the link can be reused and that clicking is enough' do
      expect(subject.body).to include('peut être réutilisé')
      expect(subject.body).to include('Cliquer sur ce lien suffit à renouveler votre connexion')
    end

    context 'with a given expiry' do
      let(:user) { instructeurs.default }

      subject { described_class.trusted_device_token_renewal(user, token, Time.zone.local(2026, 12, 1, 14, 5)) }

      it 'dates the expiry in French' do
        expect(subject.body).to include('(jusqu’au mardi 1 décembre à 14h05)')
      end

      it 'is written in English for an English-speaking reviewer' do
        user.user.update!(locale: 'en')

        expect(subject.subject).to eq("Secure connection renewal for #{APPLICATION_NAME}")
        expect(subject.body).to include('(until Tuesday 1 December at 2:05pm)')
        expect(subject.body).to include('Clicking this link is enough to renew your connection')
        expect(subject.body).not_to include('Bonjour')
      end
    end

    context 'without SafeMailer configured' do
      it { expect(subject[BalancerDeliveryMethod::FORCE_DELIVERY_METHOD_HEADER]&.value).to eq(nil) }
    end

    context 'with SafeMailer configured' do
      let(:forced_delivery_method) { :kikoo }
      before { allow(SafeMailer).to receive(:forced_delivery_method).and_return(forced_delivery_method) }
      it { expect(subject[BalancerDeliveryMethod::FORCE_DELIVERY_METHOD_HEADER]&.value).to eq(forced_delivery_method.to_s) }
    end

    context 'when perform_later is called' do
      it 'enqueues email in default queue for high priority delivery' do
        expect { subject.deliver_later }.to have_enqueued_job.on_queue(Rails.application.config.action_mailer.deliver_later_queue_name)
      end
    end
  end

  describe '#send_notifications' do
    let(:instructeur) { create(:instructeur) }
    let(:data) do
      [
        {
          procedure_libelle: 'Ma démarche',
          procedure_id: 213,
          nb_en_construction: 2,
          nb_en_instruction: 1,
          nb_processed: 3,
          nb_accepted: 1,
          nb_refused: 2,
          nb_closed_without_continuation: 0,
          nb_dossiers_with_notifications: 1,
          nb_notifications: { 'dossier_modifie' => 1, 'message' => 1, 'annotation_instructeur' => 1, 'avis_externe' => 1 },
        },
      ]
    end

    subject { described_class.send_notifications(instructeur, data) }

    it 'summarizes the dossiers of each procedure' do
      expect(subject.body).to have_link('Ma démarche', href: instructeur_procedure_url(213))
      expect(subject.body).to include('2 dossiers en construction')
      expect(subject.body).to include('1 dossier en instruction')
      expect(subject.body).to include('3 dossiers traités')
      expect(subject.body).to include('(1 accepté, 2 refusés)')
      expect(subject.body).to match(/1\s+dossier\s+avec des notifications «\u00A0nouveautés\u00A0» dont/)
      expect(subject.body).to include("«\u00A0DOSSIER MODIFIÉ\u00A0»")
      expect(subject.body).to include("«\u00A0MESSAGE\u00A0»")
      expect(subject.body).to include("«\u00A0ANNOTATION PRIVÉE\u00A0»")
      expect(subject.body).to include("«\u00A0AVIS EXTERNE\u00A0»")
    end

    it "renders the body in the instructeur's locale" do
      instructeur.user.update!(locale: 'en')
      expect(subject.body).to include('2 applications submitted')
      expect(subject.body).to include('(1 approved, 2 rejected)')
      expect(subject.body).to include('‘MODIFIED APPLICATION’')
      expect(subject.body).to include('‘MESSAGE’')
      expect(subject.body).to include('‘INTERNAL FIELD’')
      expect(subject.body).to include('‘EXTERNAL OPINION’')
      expect(subject.body).not_to include('FILE')
      expect(subject.body).not_to include('ANNOTATION')
    end
  end

  describe '#last_week_overview' do
    let(:instructeur) { create(:instructeur) }
    let(:procedure) { create(:procedure, :published, instructeurs: [instructeur]) }
    let(:dossier) { create(:dossier) }
    let(:last_week_overview) do
      procedure_overview = double('po',
        procedure: procedure,
        created_dossiers_count: 0,
        dossiers_en_construction_count: 1,
        old_dossiers_en_construction: [dossier],
        dossiers_en_instruction_count: 1,
        old_dossiers_en_instruction: [dossier],
        start_date: Date.new(2026, 11, 9))

      [procedure_overview]
    end

    before { allow(instructeur).to receive(:weekly_email_summary_data).and_return(last_week_overview) }

    subject { described_class.last_week_overview(instructeur) }

    it { expect(subject.body).to include(I18n.t("instructeur_mailer.last_week_overview.subject")) }

    it 'flags the dossiers waiting for more than a week' do
      expect(subject.body).to include('dossier en construction')
      expect(subject.body).to include('dossier est en cours d’instruction')
      expect(subject.body).to include('depuis plus de 7 jours')
      expect(subject.body).to have_link("n°\u00A0#{dossier.id}", href: instructeur_dossier_url(procedure, dossier))
    end

    it "renders the body in the instructeur's locale" do
      instructeur.user.update!(locale: 'en')
      expect(subject.body).to include('application under review')
      expect(subject.body).to include('waiting for more than 7 days')
    end

    context 'when the instructeur has no active procedures' do
      let(:procedure) { nil }
      let(:last_week_overview) { nil }

      it 'doesn’t send the email' do
        expect(subject.message).to be_kind_of(ActionMailer::Base::NullMail)
        expect(subject.body).to be_blank
      end
    end

    context 'when perform_later is called' do
      let(:custom_queue) { 'default' }
      it 'enqueues email is custom queue for non critical delivery' do
        expect { subject.deliver_later }.to have_enqueued_job.on_queue(custom_queue)
      end
    end
  end
end
