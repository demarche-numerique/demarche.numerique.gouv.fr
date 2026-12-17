# frozen_string_literal: true

require "rails_helper"

module Maintenance
  RSpec.describe T20261216RemoveUnusedReviewersTask do
    let(:user) { users.usager }
    let(:instructeur) { user.create_instructeur! }

    describe "#collection" do
      subject(:collection) { described_class.collection }

      it "counts an unused profile without changing it" do
        expect { instructeur }.to change { described_class.count }.by(1)
        expect(collection).to include(instructeur)
      end

      it "keeps administrators even without a procedure" do
        expect(collection).not_to include(users.blank_admin.create_instructeur!)
      end

      it "keeps a reviewer assigned to a closed procedure" do
        instructeur.assign_to_procedure(procedures.close)
        expect(collection).not_to include(instructeur)
      end

      it "keeps a reviewer invited by an administrator" do
        instructeur.administrateurs << administrateurs.default
        expect(collection).not_to include(instructeur)
      end

      it "keeps a reviewer who requested an opinion" do
        avis.answered.update!(claimant: instructeur)
        expect(collection).not_to include(instructeur)
      end

      it "keeps the author of a message" do
        commentaires.from_instructeur.update!(instructeur:)
        expect(collection).not_to include(instructeur)
      end

      it "keeps a reviewer who stopped following an application" do
        create(:follow, instructeur:, dossier: dossiers.en_instruction, unfollowed_at: 1.day.ago)
        expect(collection).not_to include(instructeur)
      end

      [:follow, :rdv, :dossier_notification].each do |record|
        it "keeps a reviewer with a #{record}" do
          create(record, instructeur:, dossier: dossiers.en_instruction)
          expect(collection).not_to include(instructeur)
        end
      end

      it "keeps a reviewer connected to the appointment service" do
        create(:rdv_connection, instructeur:)
        expect(collection).not_to include(instructeur)
      end

      it "keeps a reviewer with a batch operation" do
        create(:batch_operation, instructeur:, operation: :archiver)
        expect(collection).not_to include(instructeur)
      end

      [:bulk_message, :instructeurs_procedure].each do |record|
        it "keeps a reviewer with a #{record}" do
          create(record, instructeur:, procedure: procedures.individual)
          expect(collection).not_to include(instructeur)
        end
      end

      [:export, :archive].each do |record|
        it "keeps the owner of an #{record}" do
          create(record, user_profile: instructeur, groupe_instructeurs: [procedures.individual.defaut_groupe_instructeur])
          expect(collection).not_to include(instructeur)
        end
      end

      it "keeps a reviewer referenced by a legacy export" do
        create(:export, instructeur:, user_profile: instructeurs.default, groupe_instructeurs: [procedures.individual.defaut_groupe_instructeur])
        expect(collection).not_to include(instructeur)
      end
    end

    describe "#process" do
      it "removes only the reviewer profile and its login tokens, even on retry" do
        expert = user.create_expert!
        identity = create(:pro_connect_information, user:)
        token = instructeur.trusted_device_tokens.create!
        applications = user.dossiers.ids

        2.times { described_class.process(instructeur) }

        expect(user.reload.instructeur).to be_nil
        expect(TrustedDeviceToken.exists?(token.id)).to be(false)
        expect(user.expert).to eq(expert)
        expect(user.pro_connect_informations).to include(identity)
        expect(user.dossiers.ids).to match_array(applications)
      end

      it "rechecks assignments made after selection" do
        selected = described_class.collection.find(instructeur.id)
        instructeur.assign_to_procedure(procedures.individual)

        described_class.process(selected)

        expect(user.reload.instructeur).to eq(instructeur)
        expect(instructeur.reload.procedures).to include(procedures.individual)
      end

      it "keeps an assignment that becomes visible when the row lock is acquired" do
        selected = described_class.collection.find(instructeur.id)
        on_lock = -> (*, payload) do
          instructeur.assign_to_procedure(procedures.individual) if payload[:sql].include?("FOR UPDATE")
        end

        ActiveSupport::Notifications.subscribed(on_lock, "sql.active_record") do
          described_class.process(selected)
        end

        expect(user.reload.instructeur).to eq(instructeur)
        expect(instructeur.reload.procedures).to include(procedures.individual)
      end
    end
  end
end
