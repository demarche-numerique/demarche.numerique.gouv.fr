# frozen_string_literal: true

require 'active_storage_validations/matchers'

describe Champs::PieceJustificativeChamp do
  include ActiveStorageValidations::Matchers

  let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative }]) }
  let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
  let(:champ) { dossier.public_root_champs.first }

  # 1×1 24-bit bitmap
  let(:bmp_bytes) do
    ["BM", 58, 0, 54, 40, 1, 1, 1, 24, 0, 4, 0, 0, 0, 0, 0].pack("a2 V V V V V V v v V V V V V V V")
  end

  describe "validations" do
    subject { champ }

    context "by default (public context)" do
      it "rejects file bigger than max size" do
        champ.piece_justificative_file.purge

        blob = ActiveStorage::Blob.create_and_upload!(
          io: StringIO.new('x'),
          filename: 'big.pdf',
          content_type: 'application/pdf'
        )
        blob.update_column(:byte_size, Champs::PieceJustificativeChamp::FILE_MAX_SIZE + 1)

        champ.piece_justificative_file.attach(blob)

        expect(champ.valid?(:champ_value)).to be false
        expect(champ.errors[:piece_justificative_file]).to be_present
      end

      it "rejects a bitmap image" do
        champ.piece_justificative_file = [{ io: StringIO.new(bmp_bytes), filename: 'image.bmp', content_type: 'image/bmp' }]

        expect(dossier.champs_public_valid?).to be false
      end

      it "accepts a markdown file declared as the legacy text/x-markdown content type" do
        champ.piece_justificative_file.purge
        champ.piece_justificative_file.attach(io: StringIO.new('# titre'), filename: 'notes.md', content_type: 'text/x-markdown')

        expect(champ.valid?(:champ_value)).to be true
      end

      it "does not validate public PJ when validating private champs" do
        champ.piece_justificative_file = [
          {
            io: StringIO.new('x'),
            filename: 'bad.exe',
            content_type: 'application/x-ms-dos-executable',
          },
        ]

        expect(dossier.champs_public_valid?).to be false
        expect(dossier.champs_private_valid?).to be true
      end
    end

    context "when validation is disabled" do
      before { champ.type_de_champ.update(skip_pj_validation: true) }

      it "does not enforce file size on :champ_value" do
        champ.piece_justificative_file.purge
        blob = ActiveStorage::Blob.create_and_upload!(
          io: StringIO.new('x'),
          filename: 'big.pdf',
          content_type: 'application/pdf'
        )
        blob.update_column(:byte_size, Champs::PieceJustificativeChamp::FILE_MAX_SIZE + 1)
        champ.piece_justificative_file.attach(blob)

        expect(champ.valid?(:champ_value)).to be true
      end
    end

    context "when content-type validation is disabled" do
      before { champ.type_de_champ.update(skip_content_type_pj_validation: true) }

      it "does not enforce content_type on :champ_value" do
        champ.piece_justificative_file.attach(
          io: StringIO.new('x'),
          filename: 'bad.exe',
          content_type: 'application/x-ms-dos-executable'
        )

        expect(champ.valid?(:champ_value)).to be true
      end
    end
  end

  describe 'dynamic validations' do
    context 'titre_identite nature' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative, nature: 'titre_identite' }]) }
      let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
      let(:champ) { dossier.public_root_champs.first }

      it 'accepts jpeg under 20MB' do
        champ.piece_justificative_file.purge
        champ.piece_justificative_file.attach(io: StringIO.new('x' * 1024), filename: 'id.jpg', content_type: 'image/jpeg')
        expect(champ.valid?(:champ_value)).to be true
      end

      it 'rejects pdf' do
        champ.piece_justificative_file.purge
        champ.piece_justificative_file.attach(io: StringIO.new('x'), filename: 'id.pdf', content_type: 'application/pdf')
        expect(champ.valid?(:champ_value)).to be false
        expect(champ.errors[:piece_justificative_file]).to be_present
      end

      it 'rejects file bigger than 20MB' do
        champ.piece_justificative_file.purge
        blob = ActiveStorage::Blob.create_and_upload!(
          io: StringIO.new('fichier_x'),
          filename: 'id.jpg',
          content_type: 'image/jpeg'
        )
        blob.update_column(:byte_size, 21.megabytes)
        champ.piece_justificative_file.attach(blob)
        expect(champ.valid?(:champ_value)).to be false
        expect(champ.errors[:piece_justificative_file]).to be_present
      end
    end

    ['rib', 'justificatif_domicile', 'avis_impot'].each do |ocr_nature|
      context "#{ocr_nature} nature" do
        let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative, nature: ocr_nature }]) }
        let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
        let(:champ) { dossier.public_root_champs.first }

        it 'accepts pdf' do
          champ.piece_justificative_file.purge
          champ.piece_justificative_file.attach(io: StringIO.new('x'), filename: 'doc.pdf', content_type: 'application/pdf')
          expect(champ.valid?(:champ_value)).to be true
        end

        it 'rejects zip' do
          champ.piece_justificative_file.purge
          champ.piece_justificative_file.attach(io: StringIO.new('x'), filename: 'arc.zip', content_type: 'application/zip')
          expect(champ.valid?(:champ_value)).to be false
          expect(champ.errors[:piece_justificative_file]).to be_present
        end
      end
    end

    context 'pj_limit_formats with document_texte' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative, pj_limit_formats: '1', pj_format_families: ['document_texte'] }]) }
      let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
      let(:champ) { dossier.public_root_champs.first }

      it 'accepts pdf' do
        champ.piece_justificative_file.purge
        champ.piece_justificative_file.attach(io: StringIO.new('x'), filename: 'doc.pdf', content_type: 'application/pdf')
        expect(champ.valid?(:champ_value)).to be true
      end

      it 'rejects zip' do
        champ.piece_justificative_file.purge
        champ.piece_justificative_file.attach(io: StringIO.new('x'), filename: 'arc.zip', content_type: 'application/zip')
        expect(champ.valid?(:champ_value)).to be false
        expect(champ.errors[:piece_justificative_file]).to be_present
      end

      it 'accepts markdown declared as the legacy text/x-markdown content type' do
        champ.piece_justificative_file.purge
        champ.piece_justificative_file.attach(io: StringIO.new('# titre'), filename: 'notes.md', content_type: 'text/x-markdown')
        expect(champ.valid?(:champ_value)).to be true
      end
    end

    context 'pj_limit_formats enabled with empty families' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative, pj_limit_formats: '1', pj_format_families: [] }]) }
      let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
      let(:champ) { dossier.public_root_champs.first }

      it 'accepts pdf' do
        champ.piece_justificative_file.purge
        champ.piece_justificative_file.attach(io: StringIO.new('x'), filename: 'doc.pdf', content_type: 'application/pdf')
        expect(champ.valid?(:champ_value)).to be true
      end

      it 'accepts zip' do
        champ.piece_justificative_file.purge
        champ.piece_justificative_file.attach(io: StringIO.new('x'), filename: 'arc.zip', content_type: 'application/zip')
        expect(champ.valid?(:champ_value)).to be true
      end
    end
  end

  describe '#ocr_result' do
    let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative, nature: 'justificatif_domicile' }]) }
    let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
    let(:champ) { dossier.champ_data.first }

    context 'when not fetched' do
      before { allow(champ).to receive(:fetched?).and_return(false) }

      it { expect(champ.ocr_result).to be_nil }
    end

    context 'when fetched but value_json is nil' do
      before do
        allow(champ).to receive(:fetched?).and_return(true)
        allow(champ).to receive(:value_json).and_return(nil)
      end

      it { expect(champ.ocr_result).to be_nil }
    end

    context 'when fetched with value_json' do
      let(:value_json) { { 'beneficiary' => 'Jane Smith' } }

      before do
        allow(champ).to receive(:fetched?).and_return(true)
        allow(champ).to receive(:value_json).and_return(value_json)
      end

      it do
        expect(champ.ocr_result).to be_a(JustificatifDomicile)
        expect(champ.ocr_result.beneficiary).to eq('Jane Smith')
      end
    end

    context 'when nature is avis_impot' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative, nature: 'avis_impot' }]) }
      let(:value_json) { { 'reference_avis' => '2538A22409999' } }

      before do
        allow(champ).to receive(:fetched?).and_return(true)
        allow(champ).to receive(:value_json).and_return(value_json)
      end

      it do
        expect(champ.ocr_result).to be_a(AvisImpot)
        expect(champ.ocr_result.reference_avis).to eq('2538A22409999')
      end
    end

    context 'when nature is rib' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative, nature: 'rib' }]) }

      before { champ.update_columns(external_state:, value_json:) }

      context 'when fetched' do
        let(:external_state) { 'fetched' }
        let(:value_json) { { 'rib' => { 'iban' => 'FR7612345678901234567890123' } } }

        it do
          expect(champ.ocr_result).to be_a(RIB)
          expect(champ.ocr_result.iban).to eq('FR7612345678901234567890123')
        end

        context 'with the holder split into name and address' do
          let(:value_json) do
            {
              'rib' => {
                'account_holder' => "MME KAHLO FRIDA\n58 BD ROBERT",
                'account_holder_name' => 'MME KAHLO FRIDA',
                'account_holder_address' => '58 BD ROBERT',
                'iban' => 'FR7612345678901234567890123',
              },
            }
          end

          it do
            expect(champ.ocr_result.account_holder_name).to eq('MME KAHLO FRIDA')
            expect(champ.ocr_result.account_holder_address).to eq('58 BD ROBERT')
          end
        end
      end

      context 'when in external_error' do
        let(:external_state) { 'external_error' }
        let(:value_json) { nil }

        it do
          expect(champ.ocr_result).to be_a(RIB)
          expect(champ.ocr_result.to_h).to eq(account_holder: nil, bank_name: nil, bic: nil, iban: nil)
        end

        context 'once the instructeur has filled it in' do
          let(:value_json) { { 'rib' => { 'iban' => 'FR7612345678901234567890123' }, 'hint' => 'rib' } }

          it { expect(champ.ocr_result.iban).to eq('FR7612345678901234567890123') }
        end
      end

      context 'when still fetching' do
        let(:external_state) { 'fetching' }
        let(:value_json) { nil }

        it { expect(champ.ocr_result).to be_nil }
      end
    end
  end

  describe 'account holder match' do
    let_it_be(:procedure) { create(:procedure, :for_individual, public_type_de_champs: [{ type: :piece_justificative, nature: 'rib', rib_account_holder_match: '1' }]) }
    let_it_be(:dossier, refind: true) { create(:dossier, :with_individual, procedure:) }
    let(:champ) { dossier.champ_data.first }

    # Symbol keys, as the OCR service and the instructeur form write them.
    def read_rib(account_holder) = champ.update!(value_json: { rib: { account_holder: }, hint: 'rib' })
    def match = champ.reload.value_json['account_holder_match']

    it 'stores whether the holder is the applicant' do
      read_rib("M XAVIER JULIEN\n12 RUE DE LA PAIX")
      expect(champ.value_json).to eq('rib' => { 'account_holder' => "M XAVIER JULIEN\n12 RUE DE LA PAIX" }, 'hint' => 'rib', 'account_holder_match' => 'matches')

      read_rib('MME MARIE DUPONT')
      expect(match).to eq('differs')

      read_rib(nil)
      expect(match).to eq('unknown')
    end

    it 'reads a RIB carrying a key the OCR service added' do
      champ.update!(value_json: { rib: { account_holder: 'M XAVIER JULIEN', confidence: 0.9 }, hint: 'rib' })

      expect(match).to eq('matches')
    end

    it 'cannot tell without an individual' do
      dossier.individual.destroy!
      read_rib('M XAVIER JULIEN')

      expect(match).to eq('unknown')
    end

    it 'follows a change of the applicant’s identity' do
      read_rib('M XAVIER JULIEN')

      # the applicant did not edit the RIB
      expect { dossier.individual.update!(nom: 'Dupont') }.not_to change { champ.reload.updated_at }
      expect(match).to eq('differs')
    end

    context 'on a procedure for entreprises' do
      let_it_be(:procedure) { create(:procedure, public_type_de_champs: [{ type: :piece_justificative, nature: 'rib', rib_account_holder_match: '1' }]) }
      let_it_be(:dossier, refind: true) { create(:dossier, :with_entreprise, procedure:) }

      it 'follows the raison sociale' do
        read_rib('SA GRTGAZ')
        expect(match).to eq('matches')

        dossier.etablissement.update!(entreprise_raison_sociale: 'ACME')
        expect(match).to eq('differs')
      end

      it 'follows a replaced etablissement' do
        read_rib('SA ACME')

        dossier.etablissement.destroy!
        expect(match).to eq('unknown')

        create(:etablissement, dossier:, entreprise_raison_sociale: 'ACME')
        expect(match).to eq('matches')
      end
    end

    context 'when the admin did not ask for the check' do
      let_it_be(:procedure) { create(:procedure, :for_individual, public_type_de_champs: [{ type: :piece_justificative, nature: 'rib', rib_account_holder_match: '0' }]) }
      let_it_be(:dossier, refind: true) { create(:dossier, :with_individual, procedure:) }

      it do
        read_rib('M XAVIER JULIEN')
        expect(champ.value_json).not_to have_key('account_holder_match')
      end
    end
  end

  describe "#for_export" do
    subject { champ.type_de_champ.champ_value_for_export(champ) }

    it { is_expected.to eq('toto.txt') }

    context 'without attached file' do
      before { champ.piece_justificative_file.purge }
      it { is_expected.to eq(nil) }
    end
  end

  describe '#for_api' do
    before { champ.piece_justificative_file.first.blob.update(virus_scan_result:) }

    subject { champ.type_de_champ.champ_value_for_api(champ, version: 1) }

    context 'when file is safe' do
      let(:virus_scan_result) { ActiveStorage::VirusScanner::SAFE }
      it { is_expected.to include("/rails/active_storage/disk/") }
    end

    context 'when file is not scanned' do
      let(:virus_scan_result) { ActiveStorage::VirusScanner::PENDING }
      it { is_expected.to include("/rails/active_storage/disk/") }
    end

    context 'when file is infected' do
      let(:virus_scan_result) { ActiveStorage::VirusScanner::INFECTED }
      it { is_expected.to be_nil }
    end
  end
end
