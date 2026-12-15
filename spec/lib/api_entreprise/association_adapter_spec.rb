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
    before { Flipper.enable(:siaf_associations, procedure) }

    context 'for an association' do
      let(:forme_juridique_code) { '9220' }

      it 'routes to the SIAF adapter' do
        expect(subject).to be_an_instance_of(APIEntreprise::SiafAdapter)
      end
    end

    context 'when the legal form is unknown' do
      it 'routes to the SIAF adapter' do
        expect(subject).to be_an_instance_of(APIEntreprise::SiafAdapter)
      end
    end

    context 'for a foundation (93xx), not covered by SIAF' do
      let(:forme_juridique_code) { '9300' }

      it 'falls back to the RNA adapter' do
        expect(subject).to be_an_instance_of(APIEntreprise::RNAAdapter)
      end
    end
  end
end
