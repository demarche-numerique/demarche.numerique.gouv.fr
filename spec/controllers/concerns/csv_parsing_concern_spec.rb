# frozen_string_literal: true

describe CsvParsingConcern, type: :controller do
  controller(ApplicationController) do
    include CsvParsingConcern
  end

  describe '#validate_csv_upload' do
    subject { controller.validate_csv_upload(file) }

    context 'when file is a valid CSV under the size limit' do
      let(:file) { fixture_file_upload('spec/fixtures/files/modele-import-referentiel.csv', 'text/csv') }

      it { is_expected.to eq(:ok) }
    end

    context 'when file exceeds max size' do
      let(:file) { fixture_file_upload('spec/fixtures/files/modele-import-referentiel.csv', 'text/csv') }

      before { allow(file).to receive(:size).and_return(CsvParsingConcern::CSV_MAX_SIZE + 1) }

      it { is_expected.to eq(:too_large) }

      it 'does not sniff the content type' do
        expect(Marcel::MimeType).not_to receive(:for)
        subject
      end
    end

    context 'when a binary file is uploaded with text/csv declared content type' do
      let(:file) { fixture_file_upload('spec/fixtures/files/french-flag.gif', 'text/csv') }

      it { is_expected.to eq(:not_csv) }
    end

    context 'when a valid CSV is uploaded with application/vnd.ms-excel declared content type' do
      let(:file) { fixture_file_upload('spec/fixtures/files/modele-import-referentiel.csv', 'application/vnd.ms-excel') }

      it { is_expected.to eq(:ok) }
    end

    context 'when an Excel workbook is uploaded, even renamed to .csv' do
      let(:file) do
        tempfile = Tempfile.new(['export', '.csv'], binmode: true)
        tempfile.write(SpreadsheetArchitect.to_xlsx(headers: ['code'], data: [['A']]))
        tempfile.flush
        Rack::Test::UploadedFile.new(tempfile.path, 'text/csv')
      end

      it { is_expected.to eq(:spreadsheet) }
    end
  end

  describe '#parse_csv_upload' do
    let(:strict) { false }
    let(:file) do
      tempfile = Tempfile.new(['import', '.csv'], binmode: true)
      tempfile.write(content)
      tempfile.flush
      Rack::Test::UploadedFile.new(tempfile.path, 'text/csv')
    end

    subject { controller.send(:parse_csv_upload, file, keep_original_headers: true, strict:) }

    def invalid_csv(reason, **details)
      raise_error(CsvParsingConcern::InvalidCsv) do |error|
        expect(error.reason).to eq(reason)
        expect(error.details).to eq(details)
      end
    end

    {
      "" => :empty,
      "   \ncode;libelle\nA;B\n" => :empty,
      "code;libelle\n" => :no_rows,
      "Dessert Poids (g)\nÉclair au café 60\n" => :no_col_sep,
      "code;libelle\nA;\"Direction\n" => :unclosed_quote,
    }.each do |csv, reason|
      context "with #{csv.inspect}" do
        let(:content) { csv }

        it { expect { subject }.to invalid_csv(reason) }
      end
    end

    context 'with duplicate headers, a blank header or extra cells' do
      let(:content) { "code;code;\nA;B;C;D\n" }

      it 'renames them when not strict' do
        expect(subject.first.keys).to eq(['code', 'code2', 'column_3', :column_4])
      end

      context 'when strict' do
        let(:strict) { true }

        {
          "code;code\nA;B\n" => [:duplicate_headers, { headers: 'code' }],
          "code;;libelle\nA;B;C\n" => [:blank_header, { column: 2 }],
          "code;libelle\nA;B\nC;D;E\n" => [:extra_cells, { line: '3' }],
        }.each do |csv, (reason, details)|
          context "with #{csv.inspect}" do
            let(:content) { csv }

            it { expect { subject }.to invalid_csv(reason, **details) }
          end
        end
      end
    end
  end

  describe '#csv_error_message' do
    it 'interpolates the details of the error' do
      error = CsvParsingConcern::InvalidCsv.new(:extra_cells, line: '3')

      expect(controller.send(:csv_error_message, error)).to eq("Importation impossible : la ligne 3 contient plus de cellules que la ligne des en-têtes.")
    end
  end
end
