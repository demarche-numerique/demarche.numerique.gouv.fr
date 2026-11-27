# frozen_string_literal: true

describe InstructeurExportBannerConcern do
  let(:procedure) { create(:procedure) }
  let(:gi) { procedure.defaut_groupe_instructeur }
  # Explicit start: the column default is the database clock, which ignores freeze_time and travel_to.
  let(:instructeur) { create(:instructeur, groupe_instructeurs: [gi], export_banner_dismissed_at: 1.day.ago) }
  let(:colleague) { create(:instructeur, groupe_instructeurs: [gi]) }

  def ready(export)
    export.file.attach(io: StringIO.new('x'), filename: 'e.csv')
    export.update!(job_status: :generated)
    export
  end

  def requested(export)
    instructeur.request_export!(export)
    export
  end

  def pending_export(user_profile = instructeur, groupe_instructeurs: [gi])
    create(:export, :pending, groupe_instructeurs:, user_profile:)
  end

  def ready_export(user_profile = instructeur, groupe_instructeurs: [gi])
    ready(create(:export, groupe_instructeurs:, user_profile:))
  end

  # Closes what the banner shows, as the close button does.
  def dismiss
    instructeur.dismiss_export_banner!(banner_export&.id || 0)
  end

  def banner_export(pro_connect: false)
    instructeur.reload.export_for_banner(pro_connect:)
  end

  describe '#export_for_banner' do
    it 'returns nil without any export' do
      expect(banner_export).to be_nil
    end

    it 'follows the requested export through its states' do
      export = requested(pending_export)
      expect(banner_export).to eq(export)
      export.update!(job_status: :failed)
      expect(banner_export).to eq(export)
      ready(export)
      expect(banner_export).to eq(export)
    end

    it 'hides a requested export generated without its file' do
      requested(create(:export, :generated, groupe_instructeurs: [gi], user_profile: instructeur))
      expect(banner_export).to be_nil
    end

    it 'does not let a generated export without a file hide an older ready export' do
      ready = travel_to(2.minutes.ago) { ready_export(colleague) }
      create(:export, :generated, groupe_instructeurs: [gi], user_profile: colleague)
      expect(banner_export).to eq(ready)
    end

    it 'ignores own pending exports that were not the last request' do
      pending_export
      expect(banner_export).to be_nil
    end

    context 'when the requested export is dismissed while pending' do
      let!(:export) { requested(pending_export) }

      before { travel_to(1.minute.from_now) { dismiss } }

      it 'hides it until it ends' do
        expect(banner_export).to be_nil

        travel_to(2.minutes.from_now) do
          ready(export)
          expect(banner_export).to eq(export)
        end
      end

      it 'shows its failure but not while it is retried' do
        travel_to(2.minutes.from_now) do
          export.update!(job_status: :failed)
          expect(banner_export).to eq(export)
          export.update!(job_status: :pending)
          expect(banner_export).to be_nil
        end
      end

      it 'hides it when ready without its file' do
        travel_to(2.minutes.from_now) { export.update!(job_status: :generated) }
        expect(banner_export).to be_nil
      end

      it 'shows it running again when it is requested again' do
        requested(export)
        expect(banner_export).to eq(export)
      end

      it 'shows a colleague export ready meanwhile, then mine once it ends' do
        colleague_export = travel_to(2.minutes.from_now) { ready_export(colleague) }
        expect(banner_export).to eq(colleague_export)
        travel_to(3.minutes.from_now) { ready(export) }
        expect(banner_export).to eq(export)
      end

      it 'keeps waiting for it when a colleague banner is closed meanwhile' do
        travel_to(2.minutes.from_now) do
          ready_export(colleague)
          dismiss
        end
        travel_to(3.minutes.from_now) { export.update!(job_status: :failed) }
        expect(banner_export).to eq(export)
      end
    end

    context 'when automatic retries run after a failure' do
      let!(:export) { requested(pending_export) }

      def run_job(fail:)
        export.reload.compute_with_safe_stale_for_purge { raise 'boom' if fail }
      rescue RuntimeError
        nil
      end

      before { run_job(fail: true) }

      it 'does not show a dismissed failure again when a retry fails' do
        expect(banner_export).to eq(export)
        travel_to(1.minute.from_now) { dismiss }
        travel_to(2.minutes.from_now) do
          run_job(fail: true)
          expect(banner_export).to be_nil
        end
      end

      it 'shows the export ready when a retry succeeds after the failure was dismissed' do
        travel_to(1.minute.from_now) { dismiss }
        travel_to(2.minutes.from_now) do
          export.reload.file.attach(io: StringIO.new('x'), filename: 'e.csv')
          run_job(fail: false)
          expect(banner_export).to eq(export)
        end
      end
    end

    it 'hides the requested export dismissed once ready' do
      requested(ready_export)
      travel_to(1.minute.from_now) { dismiss }
      expect(banner_export).to be_nil
    end

    it 'shows a dismissed export again when it is requested again' do
      export = requested(ready_export)
      travel_to(1.minute.from_now) { dismiss }
      requested(export)
      expect(banner_export).to eq(export)
    end

    it 'does not bring back a dismissed newer colleague export when an older export is requested again' do
      export = requested(ready_export)
      travel_to(1.minute.from_now) { ready_export(colleague) }
      travel_to(2.minutes.from_now) do
        dismiss
        requested(export)
      end
      expect(banner_export).to eq(export)
    end

    it 'does not bring back a stuck export once a new one is requested' do
      requested(pending_export)
      travel_to(1.minute.from_now) { dismiss }
      export = travel_to(2.minutes.from_now) { requested(pending_export) }
      travel_to(3.minutes.from_now) { ready(export) }
      expect(banner_export).to eq(export)
    end

    it 'returns nil once the requested export is purged' do
      requested(pending_export).destroy!
      expect(banner_export).to be_nil
    end

    it 'returns nil when the instructeur left a group of the export' do
      requested(pending_export)
      instructeur.assign_to.find_by(groupe_instructeur: gi).destroy!
      expect(banner_export).to be_nil
    end

    it 'returns nil when the export also covers a group the instructeur is not in' do
      other_gi = create(:groupe_instructeur, procedure:, instructeurs: [colleague])
      requested(pending_export(groupe_instructeurs: [gi, other_gi]))
      expect(banner_export).to be_nil
    end

    it 'returns the most recently ready colleague export' do
      ready_export(colleague)
      latest = travel_to(2.minutes.from_now) { ready_export(colleague) }
      expect(banner_export).to eq(latest)
    end

    it 'ignores pending and failed colleague exports' do
      pending_export(colleague)
      create(:export, :failed, groupe_instructeurs: [gi], user_profile: colleague)
      expect(banner_export).to be_nil
    end

    it 'ignores a colleague export covering a group the instructeur is not in' do
      other_gi = create(:groupe_instructeur, procedure:, instructeurs: [colleague])
      ready_export(colleague, groupe_instructeurs: [gi, other_gi])
      expect(banner_export).to be_nil
    end

    it 'ignores colleague exports for a super admin assigned as manager' do
      instructeur.assign_to.find_by(groupe_instructeur: gi).update!(manager: true)
      ready_export(colleague)
      expect(banner_export).to be_nil
    end

    it 'ignores exports requested by an administrateur' do
      ready_export(create(:administrateur))
      expect(banner_export).to be_nil
    end

    it 'ignores a generated colleague export whose file is not attached' do
      create(:export, :generated, groupe_instructeurs: [gi], user_profile: colleague)
      expect(banner_export).to be_nil
    end

    {
      pending: -> { pending_export },
      ready: -> { ready_export },
      failed: -> { create(:export, :failed, groupe_instructeurs: [gi], user_profile: instructeur) },
    }.each do |state, build|
      it "keeps the #{state} requested export over a newer ready colleague export" do
        own = requested(instance_exec(&build))
        travel_to(1.minute.from_now) { ready_export(colleague) }
        expect(banner_export).to eq(own)
      end
    end

    it 'keeps a finished requested export until it is dismissed' do
      export = requested(ready_export)
      travel_to(1.day.from_now) { expect(banner_export).to eq(export) }
    end

    it 'starts as if everything ready before was dismissed' do
      # The column defaults to the database time of the instructeur creation (deploy time for existing ones).
      travel_to(1.hour.ago) { ready_export(colleague) }
      newcomer = create(:instructeur, groupe_instructeurs: [gi])
      expect(newcomer.reload.export_for_banner(pro_connect: false)).to be_nil
    end

    context 'when a stale banner is closed (another tab, or a session without ProConnect)' do
      let(:stale) { ready_export(colleague) }

      it 'keeps the ready requested export, never seen' do
        export = travel_to(1.minute.from_now) { requested(ready_export) }
        travel_to(2.minutes.from_now) { instructeur.dismiss_export_banner!(stale.id) }
        expect(banner_export).to eq(export)
      end

      it 'does not mute the running requested export' do
        export = travel_to(1.minute.from_now) { requested(pending_export) }
        travel_to(2.minutes.from_now) { instructeur.dismiss_export_banner!(stale.id) }
        expect(banner_export).to eq(export)
      end
    end

    it 'does not show a colleague export ready while the requested banner was open once dismissed' do
      requested(ready_export)
      travel_to(1.minute.from_now) { ready_export(colleague) }
      travel_to(2.minutes.from_now) { dismiss }
      expect(banner_export).to be_nil
    end

    it 'ignores an own failure that is not the requested export' do
      colleague_export = ready_export(colleague)
      travel_to(1.minute.from_now) { create(:export, :failed, groupe_instructeurs: [gi], user_profile: instructeur) }
      expect(banner_export).to eq(colleague_export)
    end

    it 'does not bring back the colleague export after the requested export is dismissed' do
      ready_export(colleague)
      travel_to(1.minute.from_now) { requested(pending_export) }
      travel_to(2.minutes.from_now) { dismiss }
      expect(banner_export).to be_nil
    end

    it 'shows a colleague export ready after the last dismissal' do
      ready_export(colleague)
      travel_to(1.minute.from_now) { dismiss }
      newer = travel_to(2.minutes.from_now) { ready_export(colleague) }
      expect(banner_export).to eq(newer)
    end

    context 'when the procedure is deleted' do
      before { procedure.discard! }

      [true, false].each do |pro_connect|
        context "with pro_connect: #{pro_connect}" do
          it 'hides the requested export' do
            requested(ready_export)
            expect(banner_export(pro_connect:)).to be_nil
          end

          it 'hides a colleague export' do
            ready_export(colleague)
            expect(banner_export(pro_connect:)).to be_nil
          end
        end
      end
    end

    context 'when the procedure is restricted to ProConnect' do
      before { procedure.update!(pro_connect_restriction: :instructeurs) }

      it 'hides the requested export without a ProConnect session' do
        export = requested(ready_export)
        expect(banner_export(pro_connect: false)).to be_nil
        expect(banner_export(pro_connect: true)).to eq(export)
      end

      it 'hides a colleague export without a ProConnect session' do
        export = ready_export(colleague)
        expect(banner_export(pro_connect: false)).to be_nil
        expect(banner_export(pro_connect: true)).to eq(export)
      end
    end
  end
end
