# frozen_string_literal: true

describe APIEntreprise::AssociationAdapter do
  let(:procedure) { procedures.individual }

  subject { described_class.for(procedure:, identifier:, forme_juridique_code:) }

  let(:identifier) { 'W123456789' }
  let(:forme_juridique_code) { nil }

  context 'without the :siaf_associations flag' do
    it 'routes to the RNA adapter' do
      expect(subject).to be_an_instance_of(APIEntreprise::RNAAdapter)
    end
  end

  context 'with the :siaf_associations flag' do
    let(:siaf_scope) { true }

    before do
      Flipper.enable(:siaf_associations, procedure)
      allow_any_instance_of(APIEntrepriseToken).to receive(:can_fetch_siaf_associations?).and_return(siaf_scope)
    end

    context 'for an association' do
      let(:forme_juridique_code) { '9220' }

      it 'routes to SIAF, with djepva as a fallback' do
        expect(subject).to be_an_instance_of(described_class)
      end
    end

    context 'when the legal form is unknown' do
      it 'routes to SIAF, with djepva as a fallback' do
        expect(subject).to be_an_instance_of(described_class)
      end
    end

    context 'for a legal form not covered by SIAF' do
      # 9260: association de droit local (Alsace-Moselle), 9300: fondation
      ['9260', '9300'].each do |code|
        context "(#{code})" do
          let(:forme_juridique_code) { code }

          it 'falls back to the RNA adapter' do
            expect(subject).to be_an_instance_of(APIEntreprise::RNAAdapter)
          end
        end
      end
    end

    context 'for an association reconnue d\'utilité publique (9230), covered by SIAF' do
      let(:forme_juridique_code) { '9230' }

      it 'routes to SIAF, with djepva as a fallback' do
        expect(subject).to be_an_instance_of(described_class)
      end
    end

    context 'when the token lacks the associations_mi_siaf scope' do
      let(:forme_juridique_code) { '9220' }
      let(:siaf_scope) { false }

      it 'falls back to the RNA adapter without calling SIAF' do
        expect(subject).to be_an_instance_of(APIEntreprise::RNAAdapter)
      end
    end

    context 'while one of the two SIAF endpoints is down' do
      before { allow(APIEntreprise::HealthChecker).to receive(:provider_up?) { it != :siaf_associations_dossiers } }

      it 'falls back to the RNA adapter without calling SIAF' do
        expect(subject).to be_an_instance_of(APIEntreprise::RNAAdapter)
      end
    end
  end

  describe '#to_params' do
    let(:siaf) { instance_double(APIEntreprise::SiafAdapter, to_params: siaf_result) }
    let(:djepva) { instance_double(APIEntreprise::RNAAdapter, to_params: Dry::Monads::Success({ "association_rna" => "W123456789" })) }
    let(:djepva_up) { true }

    before { allow(APIEntreprise::HealthChecker).to receive(:provider_up?).with(:djepva_association).and_return(djepva_up) }

    subject { described_class.new(siaf, fallback: djepva).to_params }

    context 'when SIAF answers' do
      let(:siaf_result) { Dry::Monads::Success({ "association_rna" => "W000000000" }) }

      it { is_expected.to eq(Dry::Monads::Success({ "association_rna" => "W000000000" })) }
    end

    context 'when SIAF fails with a retryable error' do
      let(:siaf_result) { Dry::Monads::Failure(type: :server_error, code: 502, retryable: true) }

      it 'reads djepva instead' do
        expect(subject).to eq(Dry::Monads::Success({ "association_rna" => "W123456789" }))
      end

      context 'while djepva is down too' do
        let(:djepva_up) { false }

        it 'keeps the SIAF failure, without calling djepva' do
          expect(subject).to eq(siaf_result)
          expect(djepva).not_to have_received(:to_params)
        end
      end
    end

    context 'when SIAF refuses the token' do
      let(:siaf_result) { Dry::Monads::Failure(type: :forbidden, code: 403, retryable: false) }

      it 'does not hide it behind djepva' do
        expect(subject).to eq(siaf_result)
        expect(djepva).not_to have_received(:to_params)
      end
    end
  end
end
