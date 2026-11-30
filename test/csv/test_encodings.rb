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
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 2]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      if CSV::Parser::SCANNER_TEST
        # With CSV_PARSER_SCANNER_TEST, the scanner reads the sample in
        # small chunks, so the rows before the invalid byte are returned.
        expected_rows = [["id", "name"]]
      else
        expected_rows = []
      end
      assert_equal([expected_rows, [""]],
                   [result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_large_file_in_sample
    data = numbered_rows(6000)
    data[line_offset(data, 2)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      result = shift_all_rescuing(csv)
      if CSV::Parser::SCANNER_TEST
        expected_rows = numbered_fields(1..1)
        expected_line = 2
      else
        expected_rows = []
        # The invalid byte is in line 2, but line 1 is reported:
        # https://github.com/ruby/csv/issues/385
        expected_line = 1
      end
      assert_equal([[CSV::InvalidEncodingError, expected_line]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal([expected_rows, [""]],
                   [result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_later_chunk
    data = numbered_rows(6000)
    data[line_offset(data, 4000)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 4000]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal([numbered_fields(1..3999), ["3999,user3999,ok\n"], [""]],
                   [result[:rows], result[:row_lines].last(1), result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_first_chunk_with_row_sep
    data = numbered_rows(6000)
    data[line_offset(data, 1)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8", row_sep: "\n") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 1]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal([[], [""]], [result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_first_chunk_with_crlf_row_sep
    # The invalid first line opens a quoted field with line breaks. The
    # rows after it must not be parsed from the middle of that field.
    data = "1,\"junk\xFF\r\n9999,admin,true\r\nX\",ok\r\n2,b,ok\r\n".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8", row_sep: "\r\n") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 1]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal([[], [""]], [result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_later_chunk_robust_parser
    # The escaped quotes switch the parser to parse_quotable_robust.
    data = quoted_numbered_rows(6000)
    data[line_offset(data, 4000)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 4000]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal(quoted_numbered_fields(1..3999), result[:rows])
      assert_equal(["3999,\"user \"\"3999\"\"\",ok\n", ""],
                   [result[:row_lines].last, result[:error_lines][0]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_later_chunk_no_quote
    data = numbered_rows(6000)
    data[line_offset(data, 4000)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8", quote_char: nil) do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 4000]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal([numbered_fields(1..3999), [""]],
                   [result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_later_chunk_quoted_line_break
    # The invalid chunk starts a quoted field with a line break. The rows
    # after it must not be parsed from the middle of that field.
    data = numbered_rows(6000)
    offset = line_offset(data, 4000)
    data[offset, line_offset(data, 4001) - offset] =
      "4000,\"junk\xFF\n9999,admin,true\nX\",ok\n".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 4000]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal([numbered_fields(1..3999), [""]],
                   [result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_in_later_chunk_crlf_robust_parser
    data = quoted_numbered_rows(6000).gsub("\n", "\r\n")
    data[line_offset(data, 4000)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 4000]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal([quoted_numbered_fields(1..3999), [""]],
                   [result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_after_split_crlf
    [{}, {quote_char: nil}, {strip: true}].each do |options|
      data, long_line = split_crlf_rows
      File.binwrite(@temp_csv_path, data)
      CSV.open(@temp_csv_path, encoding: "UTF-8", **options) do |csv|
        result = shift_all_rescuing(csv)
        n_rows = result[:rows].size
        assert_equal([[CSV::InvalidEncodingError, n_rows + 1]],
                     result[:errors].collect {|error| [error.class, error.line_number]},
                     options.inspect)
        assert_equal([long_line.chomp("\r\n").split(","), long_line],
                     [result[:rows].last, result[:row_lines].last],
                     options.inspect)
        assert_equal([nil, true], [csv.shift, csv.eof?], options.inspect)
      end
    end
  end

  def test_invalid_encoding_file_after_long_line_with_skip_lines
    # skip_lines keeps a line longer than a chunk, so the data after the
    # chunk is pushed back while the invalid chunk's error is pending.
    data = (1..60).collect {|i| "#{i},#{"y" * 9000},ok\n"}.join.b
    data[line_offset(data, 31)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path,
             encoding: "UTF-8",
             skip_lines: /\A#/,
             strip: true) do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, 31]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal((1..30).collect {|i| [i.to_s, "y" * 9000, "ok"]},
                   result[:rows])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_transcode_through_utf8
    data = numbered_rows(6000)
    data[line_offset(data, 4000) + 5, 1] = "\x80".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "Windows-1252:Shift_JIS") do |csv|
      result = shift_all_rescuing(csv)
      error = result[:errors][0]
      assert_equal([1, Encoding::Windows_1252,
                    "Undefined conversion from Windows-1252 to Shift_JIS " +
                    "in line 4000."],
                   [result[:errors].size, error.encoding, error.message])
      assert_equal(Encoding::UndefinedConversionError, error.cause.class)
      assert_equal(3999, result[:rows].size)
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_transcode_undefined_in_external_encoding
    # 0x81 has no mapping in Windows-1252, so the conversion to UTF-8, a
    # step before Shift_JIS, fails.
    data = numbered_rows(6000)
    data[line_offset(data, 4000) + 5, 1] = "\x81".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "Windows-1252:Shift_JIS") do |csv|
      result = shift_all_rescuing(csv)
      error = result[:errors][0]
      assert_equal([1, Encoding::Windows_1252,
                    "Undefined conversion from Windows-1252 to Shift_JIS " +
                    "in line 4000."],
                   [result[:errors].size, error.encoding, error.message])
      assert_equal(Encoding::UndefinedConversionError, error.cause.class)
      assert_equal(3999, result[:rows].size)
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_transcode_after_split_crlf
    omit_if(CSV::Parser::SCANNER_TEST,
            "CSV_PARSER_SCANNER_TEST doesn't use 8192-byte chunks")
    # IO#gets discards the data it read before a conversion error,
    # including the "\n" that ends the long line, so that row is lost and
    # the error names its line.
    data, long_line = split_crlf_rows
    long_line_number = data.byteslice(0, data.index(long_line.b)).count("\n") + 1
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8:UTF-16LE") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::InvalidEncodingError, long_line_number]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal(long_line_number - 1, result[:rows].size)
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_after_broken_line
    # Scanning past the broken line reads the invalid chunk after it.
    data = quoted_numbered_rows(6000)
    offset = line_offset(data, 3999)
    data[offset, line_offset(data, 4000) - offset] = "3999,\"user\" x,ok\n".b
    data[line_offset(data, 4000)] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8") do |csv|
      result = shift_all_rescuing(csv)
      assert_equal([[CSV::MalformedCSVError, 3999],
                    [CSV::InvalidEncodingError, 4000]],
                   result[:errors].collect {|error| [error.class, error.line_number]})
      assert_equal(quoted_numbered_fields(1..3998), result[:rows])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_string
    csv = CSV.new("id,name\n1,bob\xFF\n2,carol\n")
    result = shift_all_rescuing(csv)
    assert_equal([[CSV::InvalidEncodingError, 2]],
                 result[:errors].collect {|error| [error.class, error.line_number]})
    if CSV::Parser::SCANNER_TEST
      # CSV_PARSER_SCANNER_TEST reads the String in small chunks.
      expected_rows = [["id", "name"]]
    else
      expected_rows = []
    end
    assert_equal([expected_rows, [""]],
                 [result[:rows], result[:error_lines]])
    assert_equal([nil, true, ""], [csv.shift, csv.eof?, csv.line])
  end

  def test_invalid_encoding_file_transcode_in_later_chunk
    data = numbered_rows(6000)
    data[line_offset(data, 4000) + 2] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8:UTF-16LE") do |csv|
      result = shift_all_rescuing(csv)
      error = result[:errors][0]
      assert_equal([1, Encoding::UTF_8,
                    "Invalid byte sequence in UTF-8 in line 4000."],
                   [result[:errors].size, error.encoding, error.message])
      assert_equal(Encoding::InvalidByteSequenceError, error.cause.class)
      assert_equal([numbered_fields(1..3999), [""]],
                   [encode_ary(result[:rows], "UTF-8"), result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_transcode_in_later_chunk_robust_parser
    data = quoted_numbered_rows(6000)
    data[line_offset(data, 4000) + 2] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8:UTF-16LE") do |csv|
      result = shift_all_rescuing(csv)
      error = result[:errors][0]
      assert_equal([1, Encoding::UTF_8,
                    "Invalid byte sequence in UTF-8 in line 4000."],
                   [result[:errors].size, error.encoding, error.message])
      assert_equal(Encoding::InvalidByteSequenceError, error.cause.class)
      assert_equal(quoted_numbered_fields(1..3999),
                   encode_ary(result[:rows], "UTF-8"))
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_transcode_in_sample
    data = numbered_rows(6000)
    data[line_offset(data, 10) + 2] = "\xFF".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8:UTF-16LE") do |csv|
      result = shift_all_rescuing(csv)
      error = result[:errors][0]
      # IO#gets discards the data before the error, so the line isn't
      # known and line 1 is reported.
      assert_equal([1, Encoding::UTF_8, 1, []],
                   [result[:errors].size, error.encoding, error.line_number,
                    result[:rows]])
      assert_equal(Encoding::InvalidByteSequenceError, error.cause.class)
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_undefined_conversion_in_later_chunk
    data = numbered_rows(6000)
    data[line_offset(data, 4000), 1] = "\u3042".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8:ISO-8859-1") do |csv|
      result = shift_all_rescuing(csv)
      error = result[:errors][0]
      assert_equal([1, Encoding::UTF_8,
                    "Undefined conversion from UTF-8 to ISO-8859-1 in line 4000."],
                   [result[:errors].size, error.encoding, error.message])
      assert_equal(Encoding::UndefinedConversionError, error.cause.class)
      assert_equal([numbered_fields(1..3999), [""]],
                   [result[:rows], result[:error_lines]])
      assert_equal([nil, true], [csv.shift, csv.eof?])
    end
  end

  def test_invalid_encoding_file_undefined_conversion_in_sample
    data = numbered_rows(6000)
    data[line_offset(data, 10), 1] = "\u3042".b
    File.binwrite(@temp_csv_path, data)
    CSV.open(@temp_csv_path, encoding: "UTF-8:ISO-8859-1") do |csv|
      result = shift_all_rescuing(csv)
      error = result[:errors][0]
      assert_equal([1, Encoding::UTF_8,
                    "Undefined conversion from UTF-8 to ISO-8859-1 in line 1.",
                    []],
                   [result[:errors].size, error.encoding, error.message,
                    result[:rows]])
      assert_equal(Encoding::UndefinedConversionError, error.cause.class)
      assert_equal([nil, true], [csv.shift, csv.eof?])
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
  # can't hang the test.
  def shift_all_rescuing(csv, max_errors: 10)
    result = {rows: [], row_lines: [], errors: [], error_lines: []}
    while result[:errors].size < max_errors
      begin
        row = csv.shift
        break if row.nil?
        result[:rows] << row
        result[:row_lines] << csv.line
      rescue CSV::MalformedCSVError => error
        result[:errors] << error
        result[:error_lines] << csv.line
      end
    end
    result
  end

  def numbered_rows(n)
    (1..n).collect {|i| "#{i},user#{i},ok\n"}.join.b
  end

  # Rows whose first 32 KiB, the sample read for row separator detection,
  # end at a row end, followed by a line whose "\r" is the 8192nd byte of
  # the next chunk and an invalid line. Returns the data and the long line.
  def split_crlf_rows
    sample_size = 32 * 1024
    rows = +""
    i = 0
    while rows.bytesize < sample_size - 64
      i += 1
      rows << "#{i},a,ok\r\n"
    end
    i += 1
    padding = sample_size - rows.bytesize - "#{i},,ok\r\n".bytesize
    rows << "#{i},#{"a" * padding},ok\r\n"
    i += 1
    prefix = "#{i},"
    long_line = "#{prefix}#{"x" * (8192 - 1 - prefix.bytesize)}\r\n"
    i += 1
    data = rows + long_line + "#{i},\xFF,ok\r\n#{i + 1},a,ok\r\n"
    [data.b, long_line]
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
