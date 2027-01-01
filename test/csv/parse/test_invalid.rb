# frozen_string_literal: false

require_relative "../helper"

class TestCSVParseInvalid < Test::Unit::TestCase
  include CSVHelper

  def test_ignore_invalid_line
    csv = CSV.new(<<-CSV, headers: true, return_headers: true)
head1,head2,head3
aaa,bbb,ccc
ddd,ee"e.fff
ggg,hhh,iii
    CSV
    headers = ["head1", "head2", "head3"]
    assert_equal(CSV::Row.new(headers, headers),
                 csv.shift)
    assert_equal(CSV::Row.new(headers, ["aaa", "bbb", "ccc"]),
                 csv.shift)
    assert_equal(false, csv.eof?)
    error = assert_raise(CSV::MalformedCSVError) do
      csv.shift
    end
    assert_equal("Illegal quoting in line 3.",
                 error.message)
    assert_equal(false, csv.eof?)
    assert_equal(CSV::Row.new(headers, ["ggg", "hhh", "iii"]),
                 csv.shift)
    assert_equal(true, csv.eof?)
  end

  def test_invalid_header_row
    csv = CSV.new(<<-CSV, headers: true)
head1,he"ad2
aaa,bbb
ccc,ddd
    CSV
    assert_raise_with_message(CSV::MalformedCSVError,
                              "Illegal quoting in line 1.") do
      csv.shift
    end
    # The application can detect that the header row is invalid.
    assert_equal([true, true],
                 [csv.header_row?, csv.headers])
    # The following rows are processed without headers. The next row
    # isn't used as the header row.
    assert_equal([["aaa", "bbb"], false, nil],
                 [csv.shift, csv.header_row?, csv.headers])
    assert_equal(["ccc", "ddd"], csv.shift)
  end

  def test_invalid_header_row_header_converter
    header_converter = lambda do |header|
      raise ArgumentError, "invalid header" if header == "head2"
      header
    end
    csv = CSV.new(<<-CSV, headers: true, header_converters: header_converter)
head1,head2
aaa,bbb
    CSV
    assert_raise_with_message(ArgumentError, "invalid header") do
      csv.shift
    end
    assert_equal(["aaa", "bbb"], csv.shift)
  end

  class FlakyIO
    def initialize(data)
      @io = StringIO.new(data)
      @n_calls = 0
    end

    def gets(*args)
      @n_calls += 1
      # This isn't an error for the header row. The application may
      # retry.
      raise IO::EAGAINWaitReadable if @n_calls == 1
      @io.gets(*args)
    end

    def eof?
      @io.eof?
    end
  end

  def test_header_row_io_error
    csv = CSV.new(FlakyIO.new(<<-CSV), headers: true, row_sep: "\n")
head1,head2
aaa,bbb
    CSV
    assert_raise(IO::EAGAINWaitReadable) do
      csv.shift
    end
    assert_equal(CSV::Row.new(["head1", "head2"], ["aaa", "bbb"]),
                 csv.shift)
  end

  def test_invalid_header_row_rewind
    n_calls = 0
    header_converter = lambda do |header|
      n_calls += 1
      raise ArgumentError, "invalid header" if n_calls == 1
      header
    end
    csv = CSV.new(<<-CSV, headers: true, header_converters: header_converter)
head1,head2
aaa,bbb
    CSV
    assert_raise_with_message(ArgumentError, "invalid header") do
      csv.shift
    end
    # Headers are used again.
    csv.rewind
    assert_equal(CSV::Row.new(["head1", "head2"], ["aaa", "bbb"]),
                 csv.shift)
  end

  def test_ignore_invalid_line_cr_lf
    data = <<-CSV
"1","OK"\r
"2",""NOT" OK"\r
"3","OK"\r
CSV
    csv = CSV.new(data)

    assert_equal(['1', 'OK'], csv.shift)
    assert_raise(CSV::MalformedCSVError) { csv.shift }
    assert_equal(['3', 'OK'], csv.shift)
  end

  def test_ignore_invalid_line_followed_by_empty_lines
    Tempfile.create(["csv", ".csv"]) do |file|
      file.binmode
      file.print(%Q{"1",""NOT" OK"\n\n\n"2","OK"\n})
      file.rewind
      csv = CSV.new(file, row_sep: "\n")

      assert_raise(CSV::MalformedCSVError) { csv.shift }
      assert_equal([[], [], ["2", "OK"]], csv.to_a)
      assert_equal(4, csv.lineno)
    end
  end

  def test_ignore_invalid_line_cr_lf_split_into_chunks
    data = %Q{"1",""NOT" OK"\r\n"2","OK"\r\n}
    with_chunk_size("1") do
      csv = CSV.new(data, row_sep: "\r\n")

      assert_raise(CSV::MalformedCSVError) { csv.shift }
      assert_equal([["2", "OK"]], csv.to_a)
    end
  end

  def test_ignore_invalid_line_cr_followed_by_invalid_encoding_line
    data = %Q{"a"b\r\xff,x\rc,d\r}.force_encoding("UTF-8")
    csv = CSV.new(StringIO.new(data), row_sep: "\r")

    assert_raise_with_message(CSV::MalformedCSVError,
                              "Any value after quoted field isn't allowed " +
                              "in line 1.") do
      csv.shift
    end
    assert_raise_with_message(CSV::InvalidEncodingError,
                              "Invalid byte sequence in UTF-8 in line 2.") do
      csv.shift
    end
    assert_equal(["c", "d"], csv.shift)
  end
end
