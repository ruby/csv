# -*- coding: utf-8 -*-
# frozen_string_literal: false

require_relative "helper"

class TestCSVEncodings < Test::Unit::TestCase
  extend DifferentOFS
  include CSVHelper

  def setup
    super
    require 'tempfile'
    @temp_csv_file = Tempfile.new(%w"test_csv. .csv")
    @temp_csv_path = @temp_csv_file.path
    @temp_csv_file.close
  end

  def teardown
    @temp_csv_file.close!
    super
  end

  ########################################
  ### Hand Test Some Popular Encodings ###
  ########################################

  def test_parses_utf8_encoding
    assert_parses( [ %w[ one two … ],
                     %w[ 1   …   3 ],
                     %w[ …   5   6 ] ], "UTF-8" )
  end

  def test_parses_latin1_encoding
    assert_parses( [ %w[ one    two    Résumé ],
                     %w[ 1      Résumé 3      ],
                     %w[ Résumé 5      6      ] ], "ISO-8859-1" )
  end

  def test_parses_utf16be_encoding
    assert_parses( [ %w[ one two … ],
                     %w[ 1   …   3 ],
                     %w[ …   5   6 ] ], "UTF-16BE" )
  end

  def test_parses_shift_jis_encoding
    assert_parses( [ %w[ 一 二 三 ],
                     %w[ 四 五 六 ],
                     %w[ 七 八 九 ] ], "Shift_JIS" )
  end

  ###########################################################
  ### Try Simple Reading for All Non-dummy Ruby Encodings ###
  ###########################################################

  def test_reading_with_most_encodings
    each_encoding do |encoding|
      begin
        assert_parses( [ %w[ abc def ],
                         %w[ ghi jkl ] ], encoding )
      rescue Encoding::ConverterNotFoundError
        fail("Failed to support #{encoding.name}.")
      end
    end
  end

  def test_regular_expression_escaping
    each_encoding do |encoding|
      begin
        assert_parses( [ %w[ abc def ],
                         %w[ ghi jkl ] ], encoding, col_sep: "|" )
      rescue Encoding::ConverterNotFoundError
        fail("Failed to properly escape #{encoding.name}.")
      end
    end
  end

  def test_read_with_default_encoding
    data             = "abc"
    default_external = Encoding.default_external
    each_encoding do |encoding|
      File.open(@temp_csv_path, "wb", encoding: encoding) {|f| f << data}
      begin
        no_warnings do
          Encoding.default_external = encoding
        end
        result = CSV.read(@temp_csv_path)[0][0]
      ensure
        no_warnings do
          Encoding.default_external = default_external
        end
      end
      assert_equal(encoding, result.encoding)
    end
  end

  #######################################################################
  ### Stress Test ASCII Compatible and Non-ASCII Compatible Encodings ###
  #######################################################################

  def test_auto_line_ending_detection
    # arrange data to place a \r at the end of CSV's read ahead point
    encode_for_tests([["a" * 509]], row_sep: "\r\n") do |data|
      assert_equal("\r\n".encode(data.encoding), CSV.new(data).row_sep)
    end
  end

  def test_csv_chars_are_transcoded
    encode_for_tests([%w[abc def]]) do |data|
      %w[col_sep row_sep quote_char].each do |csv_char|
        assert_equal( "|".encode(data.encoding),
                      CSV.new(data, csv_char.to_sym => "|").send(csv_char) )
      end
    end
  end

  def test_parser_works_with_encoded_headers
    encode_for_tests([%w[one two three], %w[1 2 3]]) do |data|
      parsed = CSV.parse(data, headers: true)
      assert_all?(parsed.headers, "Wrong data encoding.") {|h| h.encoding == data.encoding}
      parsed.each do |row|
        assert_all?(row.fields, "Wrong data encoding.") {|f| f.encoding == data.encoding}
      end
    end
  end

  def test_built_in_converters_transcode_to_utf_8_then_convert
    encode_for_tests([%w[one two three], %w[1 2 3]]) do |data|
      parsed = CSV.parse(data, converters: :integer)
      assert_all?(parsed[0], "Wrong data encoding.") {|f| f.encoding == data.encoding}
      assert_equal([1, 2, 3], parsed[1])
    end
  end

  def test_built_in_header_converters_transcode_to_utf_8_then_convert
    encode_for_tests([%w[one two three], %w[1 2 3]]) do |data|
      parsed = CSV.parse( data, headers:           true,
                                header_converters: :downcase )
      assert_all?(parsed.headers, "Wrong data encoding.") {|h| h.encoding.name == "UTF-8"}
      assert_all?(parsed[0].fields, "Wrong data encoding.") {|f| f.encoding == data.encoding}
    end
  end

  def test_open_allows_you_to_set_encodings
    encode_for_tests([%w[abc def]]) do |data|
      # read and write in encoding
      File.open(@temp_csv_path, "wb:#{data.encoding.name}") { |f| f << data }
      CSV.open(@temp_csv_path, "rb:#{data.encoding.name}") do |csv|
        csv.each do |row|
          assert_all?(row, "Wrong data encoding.") {|f| f.encoding == data.encoding}
        end
      end

      # read and write with transcoding
      File.open(@temp_csv_path, "wb:UTF-32BE:#{data.encoding.name}") do |f|
        f << data
      end
      CSV.open(@temp_csv_path, "rb:UTF-32BE:#{data.encoding.name}") do |csv|
        csv.each do |row|
          assert_all?(row, "Wrong data encoding.") {|f| f.encoding == data.encoding}
        end
      end
    end
  end

  def test_foreach_allows_you_to_set_encodings
    encode_for_tests([%w[abc def]]) do |data|
      # read and write in encoding
      File.open(@temp_csv_path, "wb", encoding: data.encoding) { |f| f << data }
      CSV.foreach(@temp_csv_path, encoding: data.encoding) do |row|
        row.each {|f| assert_equal(f.encoding, data.encoding)}
      end

      # read and write with transcoding
      File.open(@temp_csv_path, "wb:UTF-32BE:#{data.encoding.name}") do |f|
        f << data
      end
      CSV.foreach( @temp_csv_path,
                   encoding: "UTF-32BE:#{data.encoding.name}" ) do |row|
        assert_all?(row, "Wrong data encoding.") {|f| f.encoding == data.encoding}
      end
    end
  end

  def test_read_allows_you_to_set_encodings
    encode_for_tests([%w[abc def]]) do |data|
      # read and write in encoding
      File.open(@temp_csv_path, "wb:#{data.encoding.name}") { |f| f << data }
      rows = CSV.read(@temp_csv_path, encoding: data.encoding.name)
      assert_all?(rows.flatten, "Wrong data encoding.") {|f| f.encoding == data.encoding}

      # read and write with transcoding
      File.open(@temp_csv_path, "wb:UTF-32BE:#{data.encoding.name}") do |f|
        f << data
      end
      rows = CSV.read( @temp_csv_path,
                       encoding: "UTF-32BE:#{data.encoding.name}" )
      assert_all?(rows.flatten, "Wrong data encoding.") {|f| f.encoding == data.encoding}
    end
  end

  #################################
  ### Write CSV in any Encoding ###
  #################################

  def test_can_write_csv_in_any_encoding
    each_encoding do |encoding|
      # test generate_line with encoding hint
      begin
        csv = %w[abc d|ef].map { |f| f.encode(encoding) }.
          to_csv(col_sep: "|", encoding: encoding.name)
      rescue Encoding::ConverterNotFoundError
        next
      end
      assert_equal(encoding, csv.encoding)

      # test generate_line with encoding guessing from fields
      csv = %w[abc d|ef].map { |f| f.encode(encoding) }.to_csv(col_sep: "|")
      assert_equal(encoding, csv.encoding)

      # writing to files
      data = encode_ary([%w[abc d,ef], %w[123 456 ]], encoding)
      CSV.open(@temp_csv_path, "wb:#{encoding.name}") do |f|
        data.each { |row| f << row }
      end
      assert_equal(data, CSV.read(@temp_csv_path, encoding: encoding.name))
    end
  end

  def test_encoding_is_upgraded_during_writing_as_needed
    data = ["foo".force_encoding("US-ASCII"), "\u3042"]
    assert_equal("US-ASCII", data.first.encoding.name)
    assert_equal("UTF-8",    data.last.encoding.name)
    assert_equal("UTF-8",    data.join('').encoding.name)
    assert_equal("UTF-8",    data.to_csv.encoding.name)
  end

  def test_encoding_is_upgraded_for_ascii_content_during_writing_as_needed
    data = ["foo".force_encoding("ISO-8859-1"), "\u3042"]
    assert_equal("ISO-8859-1", data.first.encoding.name)
    assert_equal("UTF-8",      data.last.encoding.name)
    assert_equal("UTF-8",      data.join('').encoding.name)
    assert_equal("UTF-8",      data.to_csv.encoding.name)
  end

  def test_encoding_is_not_upgraded_for_non_ascii_content_during_writing_as_needed
    data = ["\u00c0".encode("ISO-8859-1"), "\u3042"]
    assert_equal([
                   "ISO-8859-1",
                   "UTF-8",
                 ],
                 data.collect {|field| field.encoding.name})
    assert_raise(Encoding::CompatibilityError) do
      data.to_csv
    end
  end

  def test_explicit_encoding
    bug9766 = '[ruby-core:62113] [Bug #9766]'
    s = CSV.generate(encoding: "Windows-31J") do |csv|
      csv << ["foo".force_encoding("ISO-8859-1"), "\u3042"]
    end
    assert_equal(["foo,\u3042\n".encode(Encoding::Windows_31J), Encoding::Windows_31J], [s, s.encoding], bug9766)
  end

  def test_encoding_with_default_internal
    with_default_internal(Encoding::UTF_8) do
      s = CSV.generate(String.new(encoding: Encoding::Big5), encoding: Encoding::Big5) do |csv|
        csv << ["漢字"]
      end
      assert_equal(["漢字\n".encode(Encoding::Big5), Encoding::Big5], [s, s.encoding])
    end
  end

  def test_row_separator_detection_with_invalid_encoding
    csv = CSV.new("invalid,\xF8\r\nvalid,x\r\n".force_encoding("UTF-8"),
                  encoding: "UTF-8")
    assert_equal("\r\n", csv.row_sep)
  end

  def test_invalid_encoding_row_error
    csv = CSV.new("valid,x\rinvalid,\xF8\r".force_encoding("UTF-8"),
                  encoding: "UTF-8", row_sep: "\r")
    error = assert_raise(CSV::InvalidEncodingError) do
      csv.shift
      csv.shift
    end
    assert_equal([Encoding::UTF_8, "Invalid byte sequence in UTF-8 in line 2."],
                 [error.encoding, error.message])
  end

  def test_invalid_encoding_file_in_sample
    File.binwrite(@temp_csv_path, "id,name\n1,bob\xFF\n2,carol\n")
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      assert_invalid_before_parsing(csv)
    end
  end

  def test_invalid_encoding_large_file_in_sample
    # Larger than the 32 KiB sample read to detect the row separator.
    data = numbered_rows(6000)
    data[line_offset(data, 2)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      assert_invalid_before_parsing(csv)
    end
  end

  def test_invalid_encoding_string
    assert_invalid_before_parsing(CSV.new("id,name\n1,bob\xFF\n2,carol\n"))
  end

  def test_invalid_encoding_file_first_byte
    File.binwrite(@temp_csv_path, "\xFFid,name\n1,bob\n2,carol\n")
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[[CSV::InvalidEncodingError, 1, 1, true]], [], [""]],
                   [result[:errors], result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_later_chunk_robust_parser
    data = numbered_rows(6000)
    quoted_data = quoted_numbered_rows(6000)
    comma_data = (1..6000).collect {|i| "#{i},\"Smith, #{i}\",ok\n"}.join.b
    [
      # The escaped quotes switch the parser to parse_quotable_robust.
      [quoted_data, {}, quoted_numbered_fields(1..6000)],
      [quoted_data, {skip_lines: /\A#/}, quoted_numbered_fields(1..6000)],
      # So does a quoted field with the column separator.
      [comma_data, {}, (1..6000).collect {|i| [i.to_s, "Smith, #{i}", "ok"]}],
      [data, {liberal_parsing: true}, numbered_fields(1..6000)],
      [data, {strip: true}, numbered_fields(1..6000)],
      [data.gsub("\n", "\r\n"), {strip: true}, numbered_fields(1..6000)],
    ].each do |input, options, fields|
      input = input.dup
      # Line 4000 starts after the 32 KiB sample.
      input[line_offset(input, 4000)] = "\xFF".b
      File.binwrite(@temp_csv_path, input)
      CSV.open(@temp_csv_path, encoding: "UTF-8", **options) do |csv|
        result = shift_all_rescuing(csv)
        # A known limitation: the robust parser loses row 3999, the row
        # before the invalid line, and reports the error on line 3999.
        assert_equal([[[CSV::InvalidEncodingError, 3999, 3999, false]], [""]],
                     [result[:errors], result[:error_lines]],
                     options.inspect)
        assert_equal([fields[0, 3998], fields[4000..-1]],
                     [result[:rows].first(3998), result[:rows].last(2000)],
                     options.inspect)
        assert_row_count(5998, result[:rows], options.inspect)
        assert_equal([nil, true], [csv.shift, csv.eof?], options.inspect)
      end
    end
  end

  def test_invalid_encoding_file_robust_parser_buffer_after_resume
    [
      [numbered_rows(6000), {liberal_parsing: true, skip_lines: /\A#/}],
      [numbered_rows(6000).gsub(",", "::"),
       {col_sep: "::", liberal_parsing: true}],
    ].each do |input, options|
      input = input.dup
      (3000..4000).step(100) do |line|
        input[line_offset(input, line)] = "\xFF".b
      end
      File.binwrite(@temp_csv_path, input)
      CSV.open(@temp_csv_path, encoding: "UTF-8", **options) do |csv|
        lines = []
        max_buffered = 0
        n_errors = 0
        while n_errors < 20
          begin
            break if csv.shift.nil?
          rescue CSV::InvalidEncodingError
            n_errors += 1
            next
          end
          lines << csv.line
          max_buffered = [max_buffered, scanner_buffered_bytesize(csv)].max
        end
        # Each line is under 25 bytes, so a buffer of 100 bytes or more
        # holds several earlier rows.
        assert_equal([11, input.lines.last(2000), true],
                     [n_errors, lines.last(2000), max_buffered < 100],
                     options.inspect)
      end
    end
  end

  def test_invalid_encoding_file_in_first_chunk_with_row_sep
    data = numbered_rows(10)
    data[line_offset(data, 1)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8", row_sep: "\n") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 1, 1, false]],
                   result[:errors])
      assert_equal(numbered_fields(2..10), result[:rows].last(9))
      assert_row_count(9, result[:rows])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_transcode_robust_parser
    data = numbered_rows(6000)
    data[line_offset(data, 4000) + 2] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path,
             "r:UTF-8:UTF-16LE",
             liberal_parsing: true) do |csv|
      last_row = nil
      errors = []
      while errors.size < 10
        begin
          row = csv.shift
          break if row.nil?
          last_row = row
        rescue StandardError => error
          errors << error.class
        end
      end
      assert_equal([[Encoding::InvalidByteSequenceError],
                    numbered_fields(6000..6000)[0],
                    true],
                   [errors, encode_ary([last_row], "UTF-8")[0], csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_later_chunk_resumes
    data = numbered_rows(6000)
    # Line 4000 starts after the 32 KiB sample.
    data[line_offset(data, 4000)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    [{}, {quote_char: nil}].each do |options|
      CSV.open(@temp_csv_path, encoding: "UTF-8", **options) do |csv|
        result = shift_all_rescuing(csv)
        assert_equal([[[CSV::InvalidEncodingError, 4000, 4000, false]], [""]],
                     [result[:errors], result[:error_lines]],
                     options.inspect)
        assert_equal(numbered_fields(1..3999), result[:rows].first(3999),
                     options.inspect)
        assert_equal(numbered_fields(4001..6000), result[:rows].last(2000),
                     options.inspect)
        assert_row_count(5999, result[:rows], options.inspect)
        assert_equal([nil, true], [csv.shift, csv.eof?], options.inspect)
      end
    end
  end

  def test_string_input_transcode
    # U+3042 HIRAGANA LETTER A
    # U+3044 HIRAGANA LETTER I
    # U+3046 HIRAGANA LETTER U
    value = "\u3042\u3044\u3046"
    csv = CSV.new(value, encoding: "UTF-8:EUC-JP")
    assert_equal([[value.encode("EUC-JP")]],
                 csv.read)
  end

  def test_string_input_set_encoding_string
    # U+3042 HIRAGANA LETTER A
    # U+3044 HIRAGANA LETTER I
    # U+3046 HIRAGANA LETTER U
    value = "\u3042\u3044\u3046".encode("EUC-JP")
    csv = CSV.new(value.dup.force_encoding("UTF-8"), encoding: "EUC-JP")
    assert_equal([[value.encode("EUC-JP")]],
                 csv.read)
  end

  def test_string_input_set_encoding_encoding
    # U+3042 HIRAGANA LETTER A
    # U+3044 HIRAGANA LETTER I
    # U+3046 HIRAGANA LETTER U
    value = "\u3042\u3044\u3046".encode("EUC-JP")
    csv = CSV.new(value.dup.force_encoding("UTF-8"),
                  encoding: Encoding.find("EUC-JP"))
    assert_equal([[value.encode("EUC-JP")]],
                 csv.read)
  end

  private

  # Reads every row the way an importer that skips bad rows does, and
  # stops after max_errors errors so that a parser that never advances
  # can't hang the test. Each error is recorded with CSV#lineno and
  # CSV#eof? as they are right after it, and CSV#line in :error_lines.
  def shift_all_rescuing(csv, max_errors: 10)
    result = {rows: [], errors: [], error_lines: []}
    while result[:errors].size < max_errors
      begin
        row = csv.shift
        break if row.nil?
        result[:rows] << row
      rescue CSV::MalformedCSVError => error
        result[:errors] << [error.class, error.line_number, csv.lineno, csv.eof?]
        result[:error_lines] << csv.line
      end
    end
    result
  end

  # Asserts the result of an invalid byte in line 2 of data that the parser
  # checks before it parses any row: a String input, or the sample read
  # from a File to detect the row separator. Parsing stops before any row
  # is returned. With CSV_PARSER_SCANNER_TEST, the parser reads that data
  # in small chunks like the rest of the input, so it resumes after the
  # invalid line.
  def assert_invalid_before_parsing(csv)
    result = shift_all_rescuing(csv)
    if CSV::Parser::SCANNER_TEST
      assert_equal([[CSV::InvalidEncodingError, 2, 2, false]],
                   result[:errors])
    else
      assert_equal([[[CSV::InvalidEncodingError, 2, 2, true]], [], [""]],
                   [result[:errors], result[:rows], result[:error_lines]])
    end
    assert_equal([nil, true], [csv.shift, csv.eof?])
  end

  def numbered_rows(n)
    (1..n).collect {|i| "#{i},user#{i},ok\n"}.join.b
  end

  def numbered_fields(range)
    range.collect {|i| [i.to_s, "user#{i}", "ok"]}
  end

  def quoted_numbered_rows(n)
    (1..n).collect {|i| "#{i},\"user \"\"#{i}\"\"\",ok\n"}.join.b
  end

  def quoted_numbered_fields(range)
    range.collect {|i| [i.to_s, "user \"#{i}\"", "ok"]}
  end

  # Asserts the number of rows without CSV_PARSER_SCANNER_TEST. With it,
  # the parser reads in chunks shorter than a line, so the rest of an
  # invalid line can also come back as a row.
  def assert_row_count(expected, rows, message=nil)
    return if CSV::Parser::SCANNER_TEST
    assert_equal(expected, rows.size, message)
  end

  # Returns the number of bytes the parser's InputsScanner holds for the
  # data it may need again, such as the start of the current row.
  def scanner_buffered_bytesize(csv)
    parser = csv.instance_variable_get(:@parser)
    scanner = parser.instance_variable_get(:@scanner)
    scanner.instance_variable_get(:@keeps).sum do |_scanner, _start, buffer|
      buffer ? buffer.bytesize : 0
    end
  end

  def line_offset(data, line)
    offset = 0
    (line - 1).times do
      offset = data.index("\n", offset) + 1
    end
    offset
  end

  def assert_parses(fields, encoding, **options)
    encoding = Encoding.find(encoding) unless encoding.is_a? Encoding
    orig_fields = fields
    fields = encode_ary(fields, encoding)
    data = ary_to_data(fields, **options)
    parsed = CSV.parse(data, **options)
    assert_equal(fields, parsed)
    parsed.flatten.each_with_index do |field, i|
      assert_equal(encoding, field.encoding, "Field[#{i + 1}] was transcoded.")
    end
    File.open(@temp_csv_path, "wb") {|f| f.print(data)}
    CSV.open(@temp_csv_path, "rb:#{encoding}", **options) do |csv|
      csv.each_with_index do |row, i|
        assert_equal(fields[i], row)
      end
    end
    begin
      CSV.open(@temp_csv_path,
               "rb:#{encoding}:#{__ENCODING__}",
               **options) do |csv|
        csv.each_with_index do |row, i|
          assert_equal(orig_fields[i], row)
        end
      end unless encoding == __ENCODING__
    rescue Encoding::ConverterNotFoundError
    end
    options[:encoding] = encoding.name
    CSV.open(@temp_csv_path, **options) do |csv|
      csv.each_with_index do |row, i|
        assert_equal(fields[i], row)
      end
    end
    options.delete(:encoding)
    options[:external_encoding] = encoding.name
    options[:internal_encoding] = __ENCODING__.name
    begin
      CSV.open(@temp_csv_path, **options) do |csv|
        csv.each_with_index do |row, i|
          assert_equal(orig_fields[i], row)
        end
      end unless encoding == __ENCODING__
    rescue Encoding::ConverterNotFoundError
    end
  end

  def encode_ary(ary, encoding)
    ary.map { |row| row.map { |field| field.encode(encoding) } }
  end

  def ary_to_data(ary, **options)
    encoding   = ary.flatten.first.encoding
    quote_char = (options[:quote_char] || '"').encode(encoding)
    col_sep    = (options[:col_sep]    || ",").encode(encoding)
    row_sep    = (options[:row_sep]    || "\n").encode(encoding)
    ary.map { |row|
      row.map { |field|
        [quote_char, field.encode(encoding), quote_char].join('')
      }.join(col_sep) + row_sep
    }.join('').encode(encoding)
  end

  def encode_for_tests(data, **options)
    yield ary_to_data(encode_ary(data, "UTF-8"),    **options)
    yield ary_to_data(encode_ary(data, "UTF-16BE"), **options)
  end

  def each_encoding
    Encoding.list.each do |encoding|
      next if encoding.dummy?  # skip "dummy" encodings
      yield encoding
    end
  end

  def no_warnings
    old_verbose, $VERBOSE = $VERBOSE, nil
    yield
  ensure
    $VERBOSE = old_verbose
  end
end
