# frozen_string_literal: true

module CsvParsingConcern
  extend ActiveSupport::Concern

  CSV_MAX_SIZE = 1.megabyte
  CSV_MAX_LINES = 5_000
  CSV_ACCEPTED_CONTENT_TYPES = [
    "text/csv",
    "application/vnd.ms-excel",
  ].freeze
  # An .ods renamed to .csv sniffs as a bare zip.
  SPREADSHEET_CONTENT_TYPES = [
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "application/vnd.oasis.opendocument.spreadsheet",
    "application/zip",
  ].freeze
  # Refuse duplicate headers, blank headers and extra cells instead of
  # renaming them (code2, column_2…) into data nobody asked for.
  STRICT_OPTIONS = { duplicate_header_suffix: nil, missing_headers: :raise }.freeze

  # Why a CSV upload is refused, with the details its message needs.
  class InvalidCsv < StandardError
    attr_reader :reason, :details

    def initialize(reason, **details)
      @reason = reason
      @details = details
      super(reason.to_s)
    end
  end

  def validate_csv_upload(file)
    return :too_large if file.size > CSV_MAX_SIZE

    content_type = sniff_content_type(file)
    return :spreadsheet if SPREADSHEET_CONTENT_TYPES.include?(content_type)
    return :not_csv unless CSV_ACCEPTED_CONTENT_TYPES.include?(content_type)
    :ok
  end

  private

  # Validates and parses an uploaded CSV: raises InvalidCsv when it cannot
  # be used, so that the admin is told what to fix in the file.
  def parse_csv_upload(file, strict: false, **options)
    status = validate_csv_upload(file)
    raise InvalidCsv.new(status) if status != :ok

    rows = parse_csv(file, strict:, **options)
    raise InvalidCsv.new(:no_rows) if rows.empty?

    rows
  end

  def csv_error_message(error)
    t(
      "csv_parsing_concern.errors.#{error.reason}",
      max_size: ActiveSupport::NumberHelper.number_to_human_size(CSV_MAX_SIZE),
      max_lines: ActiveSupport::NumberHelper.number_to_delimited(CSV_MAX_LINES),
      **error.details
    )
  end

  def sniff_content_type(file)
    io = file.tempfile.tap(&:rewind)
    Marcel::MimeType.for(io, name: file.original_filename, declared_type: file.content_type)
  ensure
    file.tempfile&.rewind
  end

  def parse_csv(file, strict: false, strings_as_keys: true, keep_original_headers: false, convert_values_to_numeric: false, remove_empty_values: true)
    raw_content = file.read
    raise InvalidCsv.new(:empty) if raw_content.empty?

    utf8_content = ensure_utf8(raw_content)

    Tempfile.create(['referentiel', '.csv'], encoding: 'UTF-8') do |tempfile|
      tempfile.write(utf8_content)
      tempfile.rewind

      reader = SmarterCSV::Reader.new(
        tempfile.path,
        strings_as_keys:,
        keep_original_headers:,
        convert_values_to_numeric:,
        remove_empty_values:,
        # smarter_csv 1.17.x's accelerated C parser crashes with a SIGILL
        # ([BUG] Illegal instruction in new_parse_context_c) on x86_64 under
        # certain heap states. Use the pure-Ruby parser to avoid the native crash.
        acceleration: false,
        **(strict ? STRICT_OPTIONS : {})
      )
      rows = reader.process
      ensure_no_blank_header!(reader.headers) if strict
      rows
    rescue SmarterCSV::EmptyFileError
      raise InvalidCsv.new(:empty)
    rescue SmarterCSV::NoColSepDetected
      raise InvalidCsv.new(:no_col_sep)
    rescue SmarterCSV::MalformedCSV
      raise InvalidCsv.new(:unclosed_quote)
    rescue SmarterCSV::DuplicateHeaders => e
      raise InvalidCsv.new(:duplicate_headers, headers: e.headers.join(', '))
    rescue SmarterCSV::HeaderSizeMismatch => e
      raise InvalidCsv.new(:extra_cells, line: e.message[/\d+/])
    rescue CSV::MalformedCSVError, SmarterCSV::Error, ArgumentError
      raise InvalidCsv.new(:unreadable)
    end
  end

  def ensure_no_blank_header!(headers)
    blank_index = headers.index { it.to_s.strip.empty? }
    raise InvalidCsv.new(:blank_header, column: blank_index + 1) if blank_index
  end

  def ensure_utf8(content)
    detection = CharlockHolmes::EncodingDetector.detect(content)
    source_encoding = detection[:encoding] || 'Windows-1252'
    CharlockHolmes::Converter.convert(content, source_encoding, 'UTF-8')
  end
end
