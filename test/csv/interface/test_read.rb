# frozen_string_literal: false

require_relative "../helper"

class TestCSVInterfaceRead < Test::Unit::TestCase
  extend DifferentOFS
  extend CSVHelper

  def setup
    super
    @data = ""
    @data << "1\t2\t3\r\n"
    @data << "4\t5\r\n"
    @input = Tempfile.new(["interface-read", ".csv"], binmode: true)
    @input << @data
    @input.rewind
    @rows = [
      ["1", "2", "3"],
      ["4", "5"],
    ]
  end

  def teardown
    @input.close(true)
    super
  end

  def test_foreach
    rows = []
    CSV.foreach(@input.path, col_sep: "\t", row_sep: "\r\n") do |row|
      rows << row
    end
    assert_equal(@rows, rows)
  end

  def test_foreach_stringio
    string_io = StringIO.new(@data)
    rows = CSV.foreach(string_io, col_sep: "\t", row_sep: "\r\n").to_a
    assert_equal(@rows, rows)
  end

  def test_foreach_stringio_with_bom
    if RUBY_VERSION < "2.7"
      # Support to StringIO was dropped for Ruby 2.6 and earlier without BOM support:
      # https://github.com/ruby/stringio/pull/47
      omit("StringIO's BOM support isn't available with Ruby < 2.7")
    end

    string_io = StringIO.new("\ufeff#{@data}") # U+FEFF ZERO WIDTH NO-BREAK SPACE
    rows = CSV.foreach(string_io, col_sep: "\t", row_sep: "\r\n").to_a
    assert_equal(@rows, rows)
  end

  if ractor_available?
    ractor
    def test_foreach_in_ractor
      ractor = Ractor.new(@input.path) do |path|
        rows = []
        CSV.foreach(path, col_sep: "\t", row_sep: "\r\n") do |row|
          rows << row
        end
        rows
      end
      rows = [
        ["1", "2", "3"],
        ["4", "5"],
      ]
      assert_equal(rows, ractor.value)
    end
  end

  def test_foreach_mode
    rows = []
    CSV.foreach(@input.path, "r", col_sep: "\t", row_sep: "\r\n") do |row|
      rows << row
    end
    assert_equal(@rows, rows)
  end

  def test_foreach_enumerator
    rows = CSV.foreach(@input.path, col_sep: "\t", row_sep: "\r\n").to_a
    assert_equal(@rows, rows)
  end

  def test_closed?
    csv = CSV.open(@input.path, "r+", col_sep: "\t", row_sep: "\r\n")
    assert_not_predicate(csv, :closed?)
    csv.close
    assert_predicate(csv, :closed?)
  end

  def test_open_auto_close
    csv = nil
    CSV.open(@input.path) do |_csv|
      csv = _csv
    end
    assert_predicate(csv, :closed?)
  end

  def test_open_closed
    csv = nil
    CSV.open(@input.path) do |_csv|
      csv = _csv
      csv.close
    end
    assert_predicate(csv, :closed?)
  end

  def test_open_block_return_value
    return_value = CSV.open(@input.path) do
      "Return value."
    end
    assert_equal("Return value.", return_value)
  end

  def test_open_mode_integer
    CSV.open(@input.path, File::RDONLY, col_sep: "\t") do |csv|
      assert_equal(@rows, csv.read)
    end
  end

  def test_open_encoding_valid
    # U+1F600 GRINNING FACE
    # U+1F601 GRINNING FACE WITH SMILING EYES
    File.open(@input.path, "w") do |file|
      file << "\u{1F600},\u{1F601}"
    end
    CSV.open(@input.path, encoding: "utf-8") do |csv|
      assert_equal([["\u{1F600}", "\u{1F601}"]],
                   csv.to_a)
    end
  end

  def test_open_encoding_invalid
    # U+1F600 GRINNING FACE
    # U+1F601 GRINNING FACE WITH SMILING EYES
    File.open(@input.path, "w") do |file|
      file << "\u{1F600},\u{1F601}"
    end
    CSV.open(@input.path, encoding: "EUC-JP") do |csv|
      error = assert_raise(CSV::InvalidEncodingError) do
        csv.shift
      end
      assert_equal([Encoding::EUC_JP, "Invalid byte sequence in EUC-JP in line 1."],
                   [error.encoding, error.message])
    end
  end

  def test_open_encoding_invalid_line_number
    File.open(@input.path, "wb") do |file|
      file << "a,b\nc,d\n\xFF,1\n"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      error = assert_raise(CSV::InvalidEncodingError) do
        csv.read
      end
      assert_equal([Encoding::UTF_8, "Invalid byte sequence in UTF-8 in line 3."],
                   [error.encoding, error.message])
    end
  end

  def test_open_encoding_invalid_line_number_in_partial_sample
    # The row separator is detected from the first 32 KiB of a File. The
    # invalid byte is in that sample, but the file is longer than it.
    File.open(@input.path, "wb") do |file|
      file << "a,b\n\x80,1\n"
      file << "x,y\n" * 16384
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      error = assert_raise(CSV::InvalidEncodingError) do
        csv.read
      end
      assert_equal([Encoding::UTF_8, "Invalid byte sequence in UTF-8 in line 2."],
                   [error.encoding, error.message])
    end
  end

  def assert_shift_all(expected, csv)
    actual = []
    # Use the expected size as a limit to avoid an infinite loop.
    expected.size.times do
      begin
        row = csv.shift
        break if row.nil?
        actual << row
      rescue CSV::InvalidEncodingError => error
        actual << error.message
      end
    end
    actual << [:eof?, csv.eof?]
    assert_equal(expected, actual)
  end

  def test_open_encoding_invalid_continue_in_sample
    File.open(@input.path, "wb") do |file|
      file << "a,b\n\xFF,1\nc,d\n"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         "Invalid byte sequence in UTF-8 in line 2.",
                         ["c", "d"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_after_sample
    File.open(@input.path, "wb") do |file|
      # An escaped quote uses the robust parser.
      file << "a,\"b\"\"c\"\n"
      # The row separator is detected from the first 32 KiB of a File.
      # The invalid byte is after that sample.
      file << "x" * (32 * 1024) << "\n"
      file << "\xFF,1\n"
      file << "e,f\n"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      assert_shift_all([
                         ["a", "b\"c"],
                         ["x" * (32 * 1024)],
                         "Invalid byte sequence in UTF-8 in line 3.",
                         ["e", "f"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_long_line
    # The invalid line is longer than a chunk (8 KiB).
    File.open(@input.path, "wb") do |file|
      file << "a,b\n"
      file << "x" * 40000 << "\n"
      file << "\xFF" << "x" * 10000 << "\n"
      file << "c,d\n"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         ["x" * 40000],
                         "Invalid byte sequence in UTF-8 in line 3.",
                         ["c", "d"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_split_crlf
    # The "\r\n" before the invalid line is split by the chunk size
    # (8 KiB): "c,xxx...\r" and "\n\xFF,1\r\n".
    value = "x" * (8192 - "c,".bytesize - "\r".bytesize)
    File.open(@input.path, "wb") do |file|
      file << "a,b\r\nc,#{value}\r\n\xFF,1\r\ne,f\r\n"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         ["c", value],
                         "Invalid byte sequence in UTF-8 in line 3.",
                         ["e", "f"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_consecutive
    File.open(@input.path, "wb") do |file|
      file << "a,b\n\xFF\n\xFE\nc,d\n"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         "Invalid byte sequence in UTF-8 in line 2.",
                         "Invalid byte sequence in UTF-8 in line 3.",
                         ["c", "d"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_last_line
    File.open(@input.path, "wb") do |file|
      file << "a,b\nc,d\n\xFF"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         ["c", "d"],
                         "Invalid byte sequence in UTF-8 in line 3.",
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_long_line_end
    # The invalid byte is after the first chunk (8 KiB) of the line.
    File.open(@input.path, "wb") do |file|
      file << "a,b\n"
      file << "x" * 10000 << "\xFF" << "y" * 10000 << "\n"
      file << "c,d\n"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         "Invalid byte sequence in UTF-8 in line 2.",
                         ["c", "d"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_long_line_split_crlf
    # The "\r\n" of the invalid line is split by the chunk size
    # (8 KiB): "\xFFxxx...\r" and "\nc,d\r\n".
    value = "x" * (8192 - "\xFF".bytesize - "\r".bytesize)
    File.open(@input.path, "wb") do |file|
      file << "a,b\r\n\xFF#{value}\r\nc,d\r\ne,f\r\n"
    end
    CSV.open(@input.path, encoding: "UTF-8") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         "Invalid byte sequence in UTF-8 in line 2.",
                         ["c", "d"],
                         ["e", "f"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_split_row_separator_in_character
    # The invalid line is split by the chunk size (8 KiB):
    # "\xFFxxx...\u{30DD}" and "\nb|\n". "\u{30DD}" in Shift_JIS is
    # "\x83|". The "|" in it and the "\n" aren't a row separator.
    character = "\u{30DD}".encode("Shift_JIS")
    value = "x" * (8192 - "\xFF".bytesize - character.bytesize)
    File.open(@input.path, "wb") do |file|
      file << "\xFF" << value << character << "\nb|\nc|\n"
    end
    CSV.open(@input.path, encoding: "Shift_JIS", row_sep: "|\n") do |csv|
      assert_shift_all([
                         "Invalid byte sequence in Shift_JIS in line 1.",
                         ["c"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_split_repeating_row_separator
    # The "---" of the invalid line is split by the chunk size (8 KiB):
    # "\xFFxxx...--" and "--c,d---". The second "-" in the next chunk
    # belongs to the next row ("-c,d---"), not the row separator.
    value = "x" * (8192 - "\xFF".bytesize - "--".bytesize)
    File.open(@input.path, "wb") do |file|
      file << "\xFF" << value << "----c,d---"
    end
    CSV.open(@input.path, encoding: "UTF-8", row_sep: "---") do |csv|
      assert_shift_all([
                         "Invalid byte sequence in UTF-8 in line 1.",
                         ["-c", "d"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_split_repeating_row_separator_before_invalid
    # The "---" of the valid line is split by the chunk size (8 KiB):
    # "a,xxx...--" and "--\xFF---c,d---". The second "-" in the next
    # chunk belongs to the invalid line ("-\xFF---"), not the valid line.
    value = "x" * (8192 - "a,".bytesize - "--".bytesize)
    File.open(@input.path, "wb") do |file|
      file << "a," << value << "----\xFF---c,d---"
    end
    CSV.open(@input.path, encoding: "UTF-8", row_sep: "---") do |csv|
      assert_shift_all([
                         ["a", value],
                         "Invalid byte sequence in UTF-8 in line 2.",
                         ["c", "d"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_transcode
    File.open(@input.path, "wb") do |file|
      file << "a,b\n"
      # The row separator is detected from the first 32 KiB of a File.
      # The invalid byte is after that sample.
      file << "x" * (32 * 1024) << "\n"
      # The second invalid byte is found while skipping the invalid line.
      file << "c\xFFd\xFEe\n"
      file << "f,g\n"
    end
    # liberal_parsing uses the robust parser.
    CSV.open(@input.path,
             encoding: "UTF-8:ISO-8859-1",
             liberal_parsing: true) do |csv|
      assert_shift_all([
                         ["a", "b"],
                         ["x" * (32 * 1024)],
                         "Invalid byte sequence in UTF-8 in line 3.",
                         ["f", "g"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_transcode_undefined_conversion
    File.open(@input.path, "wb") do |file|
      file << "a,b\n"
      # The row separator is detected from the first 32 KiB of a File.
      # The undefined character is after that sample.
      file << "x" * (32 * 1024) << "\n"
      # U+3042 HIRAGANA LETTER A isn't in ISO-8859-1.
      file << "c\u3042d,e\n"
      file << "f,g\n"
    end
    CSV.open(@input.path, encoding: "UTF-8:ISO-8859-1") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         ["x" * (32 * 1024)],
                         "Undefined conversion of U+3042 from UTF-8 to " +
                         "ISO-8859-1 in line 3.",
                         ["f", "g"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_transcode_in_sample
    File.open(@input.path, "wb") do |file|
      file << "a,b\n"
      # The row separator is detected from the first 32 KiB of a File.
      # The invalid byte is in that sample.
      file << "c\xFFd,e\n"
      file << "f,g\n"
    end
    CSV.open(@input.path, encoding: "UTF-8:ISO-8859-1") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         "Invalid byte sequence in UTF-8 in line 2.",
                         ["f", "g"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_transcode_in_sample_crlf
    File.open(@input.path, "wb") do |file|
      file << "a,b\r\n"
      # The invalid byte is in the sample to detect the row separator.
      # The rest of the invalid line is skipped by the detected row
      # separator.
      file << "c\xFFd,e\r\n"
      file << "f,g\r\n"
    end
    CSV.open(@input.path, encoding: "UTF-8:ISO-8859-1") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         "Invalid byte sequence in UTF-8 in line 2.",
                         ["f", "g"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_transcode_in_sample_multiple
    File.open(@input.path, "wb") do |file|
      file << "a,b\n"
      # IO#gets raises an error for each invalid byte in the line.
      file << "c\xFFd\xFFe,f\n"
      file << "g,h\n"
    end
    CSV.open(@input.path, encoding: "UTF-8:ISO-8859-1") do |csv|
      assert_shift_all([
                         ["a", "b"],
                         "Invalid byte sequence in UTF-8 in line 2.",
                         ["g", "h"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_invalid_encoding_continue_transcode_in_sample_cr_pipe
    IO.pipe do |input, output|
      # Don't convert CR to LF on Windows.
      input.binmode
      input.set_encoding("UTF-8:ISO-8859-1")
      output.binmode
      # A pipe isn't seekable. There is no LF. Only this line is lost.
      output << "a,b\rc,d\re\xFFf,g\rh,i\r"
      output.close
      csv = CSV.new(input)
      assert_shift_all([
                         ["a", "b"],
                         ["c", "d"],
                         "Invalid byte sequence in UTF-8 in line 3.",
                         ["h", "i"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_invalid_encoding_continue_transcode_in_sample_quoted_cr_pipe
    IO.pipe do |input, output|
      # Don't convert CR to LF on Windows.
      input.binmode
      input.set_encoding("UTF-8:ISO-8859-1")
      output.binmode
      # The CR in the quoted field isn't a line ending.
      output << "\"a\rx\",b\nc,d\ne\xFFf,g\nh,i\n"
      output.close
      csv = CSV.new(input)
      assert_shift_all([
                         ["a\rx", "b"],
                         ["c", "d"],
                         "Invalid byte sequence in UTF-8 in line 3.",
                         ["h", "i"],
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_invalid_encoding_continue_transcode_in_sample_only_invalid
    IO.pipe do |input, output|
      input.set_encoding("UTF-8:ISO-8859-1")
      output.binmode
      # The sample has only the error. It has no data.
      output << "c\xFF"
      output.close
      csv = CSV.new(input)
      assert_shift_all([
                         "Invalid byte sequence in UTF-8 in line 1.",
                         [:eof?, true],
                       ],
                       csv)
    end
  end

  def test_open_encoding_invalid_continue_transcode_in_sample_fifo
    omit("FIFO isn't supported") unless File.respond_to?(:mkfifo)
    path = "#{@input.path}.fifo"
    File.mkfifo(path)
    begin
      writer = Thread.new do
        File.open(path, "wb") do |fifo|
          fifo << "a,b\n"
          # A FIFO is a File but it isn't seekable.
          fifo << "c\xFFd,e\n"
          fifo << "f,g\n"
        end
      end
      CSV.open(path, encoding: "UTF-8:ISO-8859-1") do |csv|
        assert_shift_all([
                           ["a", "b"],
                           "Invalid byte sequence in UTF-8 in line 2.",
                           ["f", "g"],
                           [:eof?, true],
                         ],
                         csv)
      end
      writer.join
    ensure
      File.unlink(path)
    end
  end

  def test_open_encoding_converter_not_found
    File.open(@input.path, "wb") do |file|
      file << "a,b\n"
    end
    # The converter from GB1988 to UTF-8 doesn't exist.
    assert_raise(Encoding::ConverterNotFoundError) do
      CSV.open(@input.path, "rb:GB1988:UTF-8", row_sep: "\n") do |csv|
        csv.shift
      end
    end
  end

  def test_open_encoding_nonexistent
    _output, error = capture_output do
      CSV.open(@input.path, encoding: "nonexistent") do
      end
    end
    assert_equal("path:0: warning: Unsupported encoding nonexistent ignored\n",
                 error.gsub(/\A.+:\d+: /, "path:0: "))
  end

  def test_open_encoding_utf_8_with_bom
    # U+FEFF ZERO WIDTH NO-BREAK SPACE, BOM
    # U+1F600 GRINNING FACE
    # U+1F601 GRINNING FACE WITH SMILING EYES
    File.open(@input.path, "w") do |file|
      file << "\u{FEFF}\u{1F600},\u{1F601}"
    end
    CSV.open(@input.path, encoding: "bom|utf-8") do |csv|
      assert_equal([["\u{1F600}", "\u{1F601}"]],
                   csv.to_a)
    end
  end

  def test_open_invalid_byte_sequence_in_utf_8
    CSV.open(@input.path, "w", encoding: Encoding::CP932) do |rows|
      error = assert_raise(Encoding::InvalidByteSequenceError) do
        rows << ["\x82\xa0"]
      end
      assert_equal('"\x82" on UTF-8',
                   error.message)
    end
  end

  def test_open_with_invalid_nil
    CSV.open(@input.path, "w", encoding: Encoding::CP932, invalid: nil) do |rows|
      error = assert_raise(Encoding::InvalidByteSequenceError) do
        rows << ["\x82\xa0"]
      end
      assert_equal('"\x82" on UTF-8',
                   error.message)
    end
  end

  def test_open_with_invalid_replace
    CSV.open(@input.path, "w", encoding: Encoding::CP932, invalid: :replace) do |rows|
      rows << ["\x82\xa0".force_encoding(Encoding::UTF_8)]
    end
    CSV.open(@input.path, encoding: Encoding::CP932) do |csv|
      assert_equal([["??"]],
                   csv.to_a)
    end
  end

  def test_open_with_invalid_replace_and_replace_string
    CSV.open(@input.path, "w", encoding: Encoding::CP932, invalid: :replace, replace: "X") do |rows|
      rows << ["\x82\xa0".force_encoding(Encoding::UTF_8)]
    end
    CSV.open(@input.path, encoding: Encoding::CP932) do |csv|
      assert_equal([["XX"]],
                   csv.to_a)
    end
  end

  def test_open_with_undef_replace
    # U+00B7 Middle Dot
    CSV.open(@input.path, "w", encoding: Encoding::CP932, undef: :replace) do |rows|
      rows << ["\u00B7"]
    end
    CSV.open(@input.path, encoding: Encoding::CP932) do |csv|
      assert_equal([["?"]],
                   csv.to_a)
    end
  end

  def test_open_with_undef_replace_and_replace_string
    # U+00B7 Middle Dot
    CSV.open(@input.path, "w", encoding: Encoding::CP932, undef: :replace, replace: "X") do |rows|
      rows << ["\u00B7"]
    end
    CSV.open(@input.path, encoding: Encoding::CP932) do |csv|
      assert_equal([["X"]],
                   csv.to_a)
    end
  end

  def test_open_with_newline
    CSV.open(@input.path, col_sep: "\t", universal_newline: true) do |csv|
      assert_equal(@rows, csv.to_a)
    end
    File.binwrite(@input.path, "1,2,3\r\n" "4,5\n")
    CSV.open(@input.path, newline: :universal) do |csv|
      assert_equal(@rows, csv.to_a)
    end
  end

  def test_open_with_bom
    if /mingw|mswin/.match?(RUBY_PLATFORM)
      omit("BOM detection on Windows may be buggy: Bug #20526")
    end
    csv_data = @input.read
    bom = "\ufeff" # U+FEFF ZERO WIDTH NO-BREAK SPACE
    File.binwrite(@input.path, "#{bom}#{csv_data}")
    @input.rewind
    CSV.open(@input.path, col_sep: "\t") do |csv|
      assert_equal(@rows, csv.to_a)
    end
  end

  def test_parse
    assert_equal(@rows,
                 CSV.parse(@data, col_sep: "\t", row_sep: "\r\n"))
  end

  def test_parse_block
    rows = []
    CSV.parse(@data, col_sep: "\t", row_sep: "\r\n") do |row|
      rows << row
    end
    assert_equal(@rows, rows)
  end

  def test_parse_enumerator
    rows = CSV.parse(@data, col_sep: "\t", row_sep: "\r\n").to_a
    assert_equal(@rows, rows)
  end

  def test_parse_headers_only
    table = CSV.parse("a,b,c", headers: true)
    assert_equal([
                   ["a", "b", "c"],
                   [],
                 ],
                 [
                   table.headers,
                   table.each.to_a,
                 ])
  end

  def test_parse_line
    assert_equal(["1", "2", "3"],
                 CSV.parse_line("1;2;3", col_sep: ";"))
  end

  def test_parse_line_shortcut
    assert_equal(["1", "2", "3"],
                 "1;2;3".parse_csv(col_sep: ";"))
  end

  def test_parse_line_empty
    assert_equal(nil, CSV.parse_line(""))  # to signal eof
  end

  def test_parse_line_empty_line
    assert_equal([], CSV.parse_line("\n1,2,3"))
  end

  def test_read
    assert_equal(@rows,
                 CSV.read(@input.path, col_sep: "\t", row_sep: "\r\n"))
  end

  if ractor_available?
    ractor
    def test_read_in_ractor
      ractor = Ractor.new(@input.path) do |path|
        CSV.read(path, col_sep: "\t", row_sep: "\r\n")
      end
      rows = [
        ["1", "2", "3"],
        ["4", "5"],
      ]
      assert_equal(rows, ractor.value)
    end
  end

  def test_readlines
    assert_equal(@rows,
                 CSV.readlines(@input.path, col_sep: "\t", row_sep: "\r\n"))
  end

  def test_open_read
    rows = CSV.open(@input.path, col_sep: "\t", row_sep: "\r\n") do |csv|
      csv.read
    end
    assert_equal(@rows, rows)
  end

  def test_open_readlines
    rows = CSV.open(@input.path, col_sep: "\t", row_sep: "\r\n") do |csv|
      csv.readlines
    end
    assert_equal(@rows, rows)
  end

  def test_table
    table = CSV.table(@input.path, col_sep: "\t", row_sep: "\r\n")
    assert_equal(CSV::Table.new([
                                  CSV::Row.new([:"1", :"2", :"3"], [4, 5, nil]),
                                ]),
                 table)
  end

  def test_shift  # aliased as gets() and readline()
    CSV.open(@input.path, "rb+", col_sep: "\t", row_sep: "\r\n") do |csv|
      rows = [
        csv.shift,
        csv.shift,
        csv.shift,
      ]
      assert_equal(@rows + [nil],
                   rows)
    end
  end

  def test_enumerator
    CSV.open(@input.path, col_sep: "\t", row_sep: "\r\n") do |csv|
      assert_equal(@rows, csv.each.to_a)
    end
  end

  def test_shift_and_each
    CSV.open(@input.path, col_sep: "\t", row_sep: "\r\n") do |csv|
      rows = []
      rows << csv.shift
      rows.concat(csv.each.to_a)
      assert_equal(@rows, rows)
    end
  end

  def test_each_twice
    CSV.open(@input.path, col_sep: "\t", row_sep: "\r\n") do |csv|
      assert_equal([
                     @rows,
                     [],
                   ],
                   [
                     csv.each.to_a,
                     csv.each.to_a,
                   ])
    end
  end

  def test_eof?
    eofs = []
    CSV.open(@input.path, col_sep: "\t", row_sep: "\r\n") do |csv|
      eofs << csv.eof?
      csv.shift
      eofs << csv.eof?
      csv.shift
      eofs << csv.eof?
    end
    assert_equal([false, false, true],
                 eofs)
  end

  def test_new_nil
    assert_raise_with_message ArgumentError, "Cannot parse nil as CSV" do
      CSV.new(nil)
    end
  end

  def test_options_not_modified
    options = {}.freeze
    CSV.foreach(@input.path, **options)
    CSV.open(@input.path, **options) {}
    CSV.parse("", **options)
    CSV.parse_line("", **options)
    CSV.read(@input.path, **options)
    CSV.readlines(@input.path, **options)
    CSV.table(@input.path, **options)
  end
end
