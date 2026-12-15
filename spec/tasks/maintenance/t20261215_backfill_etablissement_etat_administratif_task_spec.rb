# frozen_string_literal: true

require "rails_helper"

module Maintenance
  RSpec.describe T20261215BackfillEtablissementEtatAdministratifTask do
    include Dry::Monads[:result]

    let(:dossier) { dossiers.entreprise_en_instruction }
    let(:procedure) { dossier.procedure }
    let(:etablissement) { dossier.etablissement }
    let(:siret) { dossiers.entreprise_en_instruction.etablissement.siret }
    let(:fetched) { Etablissement.new(siret:, etat_administratif: "fermé", date_fermeture: Date.new(2016, 11, 28)) }

    before do
      # CI has no API_ENTREPRISE_KEY: the procedure carries a token of its own.
      procedure.update_column(:api_entreprise_token, JWT.encode({ exp: 1.year.from_now.to_i }, nil, "none"))
      allow(APIEntreprise::Sirene).to receive(:fetch_etablissement).and_return(Success(fetched))
    end

    describe "#collection" do
      subject(:collection) { described_class.collection }

      it "takes the dossiers en construction and en instruction" do
        expect(collection).to include(dossiers.avec_siret, dossiers.entreprise_en_instruction)
      end

      it "leaves out the other states" do
        expect(collection).not_to include(dossiers.brouillon, dossiers.accepte, dossiers.refuse)
      end
    end

    describe "#process" do
      subject(:process) { described_class.process(dossier) }

      it "stores the state and the closing date of the demandeur etablissement" do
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
        let(:champ_etablissement) { create(:etablissement, siret: "41816609600051") }
        let(:champ) { dossier.champ_data.first }

        before do
          etablissement.update_columns(etat_administratif: "actif")
          champ.update_columns(etablissement_id: champ_etablissement.id, value_json: { "siret" => "41816609600051" })
        end

        it "stores its state too" do
          process

          expect(champ_etablissement.reload.etat_administratif).to eq("fermé")
          expect(APIEntreprise::Sirene).to have_received(:fetch_etablissement).once.with("41816609600051", procedure.id)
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
      end

      context "when the demandeur and a SIRET champ share the SIRET" do
        let(:champ_etablissement) { create(:etablissement, siret:) }

        before { dossier.champ_data.first.update_columns(etablissement_id: champ_etablissement.id) }

        it "calls the API once for both" do
          process

          expect([etablissement.reload, champ_etablissement.reload].map(&:etat_administratif)).to eq(["fermé", "fermé"])
          expect(APIEntreprise::Sirene).to have_received(:fetch_etablissement).once
        end
      end

      context "when the state is already stored" do
        before { etablissement.update_columns(etat_administratif: "actif") }

        it "does not call the API" do
          process

          expect(APIEntreprise::Sirene).not_to have_received(:fetch_etablissement)
          expect(etablissement.reload.etat_administratif).to eq("actif")
        end
      end

      context "when the dossier has no etablissement" do
        let(:dossier) { dossiers.en_construction }

        it "does not call the API" do
          process

          expect(APIEntreprise::Sirene).not_to have_received(:fetch_etablissement)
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
        let(:champ_etablissement) { create(:etablissement, siret: "41816609600051") }

        before do
          dossier.champ_data.first.update_columns(etablissement_id: champ_etablissement.id)
          allow(APIEntreprise::Sirene).to receive(:fetch_etablissement).and_return(Failure(type: :unauthorized, code: 401, retryable: false))
        end

        it "marks the token as rejected and stops calling the API" do
          process

          expect(procedure.reload.api_entreprise_token_rejected?).to be true
          expect(APIEntreprise::Sirene).to have_received(:fetch_etablissement).once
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
