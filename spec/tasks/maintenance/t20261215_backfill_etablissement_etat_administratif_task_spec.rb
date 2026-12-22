# frozen_string_literal: true

require "rails_helper"

module Maintenance
  RSpec.describe T20261215BackfillEtablissementEtatAdministratifTask do
    include Dry::Monads[:result]

    let(:dossier) { dossiers.entreprise_en_instruction }
    let(:procedure) { dossier.procedure }
    let(:etablissement) { dossier.etablissement }
    let(:siret) { etablissement.siret }
    let(:fetched) { Etablissement.new(siret:, etat_administratif: "fermé", date_fermeture: Date.new(2016, 11, 28)) }

    before do
      # CI has no API_ENTREPRISE_KEY: the procedure carries a token of its own.
      procedure.update_column(:api_entreprise_token, JWT.encode({ exp: 1.year.from_now.to_i }, nil, "none"))
      allow(APIEntreprise::Sirene).to receive(:fetch_etablissement).and_return(Success(fetched))
    end

    # The seeded procedure has no SIRET champ: its first champ stands in for one.
    def siret_champ_etablissement(of:, siret: "41816609600051")
      create(:etablissement, siret:).tap do |champ_etablissement|
        of.champ_data.first.update_columns(type: "Champs::SiretChamp", etablissement_id: champ_etablissement.id, value_json: { "siret" => siret })
      end
    end

    describe "#collection" do
      subject(:collection) { described_class.collection }

      it "takes the demandeur etablissement of the dossiers not yet decided, brouillons included" do
        brouillon = create(:etablissement, dossier: dossiers.brouillon)

        expect(collection).to include(dossiers.avec_siret.etablissement, etablissement, brouillon)
      end

      it "takes the etablissement of a SIRET champ" do
        expect(collection).to include(siret_champ_etablissement(of: dossier))
      end

      it "leaves out the decided dossiers and the etablissements already filled" do
        decided = create(:etablissement, dossier: dossiers.accepte)
        etablissement.update_columns(etat_administratif: "actif")

        expect(collection).not_to include(decided, etablissement)
      end
    end

    describe ".count" do
      it "skips the count, too slow on the champs table" do
        expect(described_class.count).to be_nil
      end
    end

    describe "#process" do
      subject(:process) { described_class.process(etablissement) }

      it "stores the state and the closing date" do
        process

        expect(etablissement.reload).to have_attributes(etat_administratif: "fermé", date_fermeture: Date.new(2016, 11, 28))
        expect(APIEntreprise::Sirene).to have_received(:fetch_etablissement).with(siret, procedure.id)
      end

      it "leaves the other columns and the dossier untouched" do
        expect { process }.not_to change { [etablissement.reload.entreprise_etat_administratif, etablissement.updated_at, dossier.reload.updated_at] }
      end

      context "with an active etablissement" do
        let(:fetched) { Etablissement.new(siret:, etat_administratif: "actif") }

        it "stores the state without closing date" do
          process

          expect(etablissement.reload).to have_attributes(etat_administratif: "actif", date_fermeture: nil)
        end
      end

      context "with the etablissement of a SIRET champ" do
        let(:etablissement) { siret_champ_etablissement(of: dossiers.entreprise_en_instruction) }
        let(:champ) { dossier.champ_data.first }

        it "calls the API with the procedure of the champ dossier" do
          process

          expect(etablissement.reload.etat_administratif).to eq("fermé")
          expect(APIEntreprise::Sirene).to have_received(:fetch_etablissement).with("41816609600051", procedure.id)
        end

        it "adds the state to the champ value read by its columns" do
          expect { process }.not_to change { champ.reload.updated_at }

          expect(champ.value_json).to eq("siret" => "41816609600051", "etat_administratif" => "fermé", "date_fermeture" => "2016-11-28")
        end

        context "with an active etablissement" do
          let(:fetched) { Etablissement.new(siret:, etat_administratif: "actif") }

          it "adds no closing date" do
            process

            expect(champ.reload.value_json).to eq("siret" => "41816609600051", "etat_administratif" => "actif")
          end
        end

        context "when the champ cannot be written" do
          before do
            allow(ChampData).to receive(:where).and_raise(ActiveRecord::LockWaitTimeout)
            allow(Sentry).to receive(:capture_exception)
          end

          it "leaves the etablissement to the next run" do
            process

            expect(Sentry).to have_received(:capture_exception).with(an_instance_of(ActiveRecord::LockWaitTimeout))
            expect(etablissement.reload.etat_administratif).to be_nil
          end
        end
      end

      context "when another dossier has the same SIRET" do
        let(:other) { dossiers.avec_siret.etablissement }

        before do
          other.update_columns(siret:)
          allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
        end

        it "calls the API once for both" do
          described_class.process(etablissement)
          described_class.process(other)

          expect([etablissement.reload, other.reload].map(&:etat_administratif)).to eq(["fermé", "fermé"])
          expect(APIEntreprise::Sirene).to have_received(:fetch_etablissement).once
        end
      end

      context "when the procedure has no usable token" do
        before { procedure.update_column(:api_entreprise_token_rejected_at, Time.current) }

        it "does not call the API" do
          process

          expect(APIEntreprise::Sirene).not_to have_received(:fetch_etablissement)
          expect(etablissement.reload.etat_administratif).to be_nil
        end
      end

      context "when the API fails" do
        before { allow(APIEntreprise::Sirene).to receive(:fetch_etablissement).and_return(Failure(type: :rate_limited, code: 429, retryable: true)) }

        it "leaves the etablissement as it was" do
          expect { process }.not_to raise_error

          expect(etablissement.reload).to have_attributes(etat_administratif: nil, date_fermeture: nil)
        end
      end

      context "when the API rejects the token of the procedure" do
        before { allow(APIEntreprise::Sirene).to receive(:fetch_etablissement).and_return(Failure(type: :unauthorized, code: 401, retryable: false)) }

        it "marks the token as rejected" do
          process

          expect(procedure.reload.api_entreprise_token_rejected?).to be true
        end
      end

      context "when the API rejects the instance token" do
        before do
          procedure.update_column(:api_entreprise_token, nil)
          allow(ENV).to receive(:[]).and_call_original
          allow(ENV).to receive(:[]).with("API_ENTREPRISE_KEY").and_return(JWT.encode({ exp: 1.year.from_now.to_i }, nil, "none"))
          allow(APIEntreprise::Sirene).to receive(:fetch_etablissement).and_return(Failure(type: :unauthorized, code: 401, retryable: false))
        end

        it "stops the run, as every next call would be refused too" do
          expect { process }.to raise_error(described_class::InstanceTokenRefusedError)

          expect(etablissement.reload.etat_administratif).to be_nil
        end
      end

      context "when the instance token has expired" do
        before do
          procedure.update_column(:api_entreprise_token, nil)
          allow(ENV).to receive(:[]).and_call_original
          allow(ENV).to receive(:[]).with("API_ENTREPRISE_KEY").and_return(JWT.encode({ exp: 1.day.ago.to_i }, nil, "none"))
        end

        it "stops the run instead of skipping every procedure that uses it" do
          expect { process }.to raise_error(described_class::InstanceTokenRefusedError)

          expect(APIEntreprise::Sirene).not_to have_received(:fetch_etablissement)
        end
      end

      context "when something raises" do
        before do
          allow(APIEntreprise::Sirene).to receive(:fetch_etablissement).and_raise(Redis::CannotConnectError)
          allow(Sentry).to receive(:capture_exception)
        end

        it "reports it and lets the run go on" do
          expect { process }.not_to raise_error

          expect(Sentry).to have_received(:capture_exception).with(an_instance_of(Redis::CannotConnectError))
        end
      end
    end

    describe ".throttled?" do
      before { allow(APIEntreprise::HealthChecker).to receive(:provider_up?).with(:insee_sirene).and_return(true) }

      it "lets the task run while the quota is unknown" do
        allow(APIEntreprise::RateLimiter).to receive(:remaining).and_return(nil)

        expect(described_class.throttled?).to be false
      end

      it "pauses the task when the quota left is kept for the usagers" do
        allow(APIEntreprise::RateLimiter).to receive(:remaining).with(APIEntreprise::API::DEFAULT_POOL).and_return(199)

        expect(described_class.throttled?).to be true
      end

      it "pauses the task when Sirene is down" do
        allow(APIEntreprise::RateLimiter).to receive(:remaining).and_return(nil)
        allow(APIEntreprise::HealthChecker).to receive(:provider_up?).with(:insee_sirene).and_return(false)

        expect(described_class.throttled?).to be true
      end
    end
  end
end
