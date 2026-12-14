# -*- coding: utf-8 -*-
# frozen_string_literal: false

require_relative "../helper"

class TestCSVParseRowSeparator < Test::Unit::TestCase
  extend DifferentOFS
  include CSVHelper

  def test_multiple_characters
    with_chunk_size("1") do
      assert_equal([["a"], ["b"]],
                   CSV.parse("a\r\nb\r\n", row_sep: "\r\n"))
    end
  end

  def test_empty_string
    assert_equal([["a", "b\n1", "2\n"]],
                 CSV.parse("a,b\n1,2\n", row_sep: ""))
  end

  def test_nil
    assert_equal([["a", "b\n1", "2\n"]],
                 CSV.parse("a,b\n1,2\n", row_sep: nil))
  end

  def test_empty_string_with_empty_input
    assert_equal([], CSV.parse("", row_sep: ""))
  end

  def test_empty_string_without_newline
    assert_equal([["abc"]], CSV.parse("abc", row_sep: ""))
  end

  def test_empty_string_with_no_quote_char
    assert_equal([["a", "b\n1", "2\n"]],
                 CSV.parse("a,b\n1,2\n", row_sep: "", quote_char: nil))
  end

  def test_empty_string_with_chunk_size
    with_chunk_size("1") do
      assert_equal([["a", "b\n1", "2\n"]],
                   CSV.parse("a,b\n1,2\n", row_sep: ""))
      assert_equal([], CSV.parse("", row_sep: ""))
      assert_equal([["abc"]], CSV.parse("abc", row_sep: ""))
    end
  end

  def test_empty_string_with_multibyte
    with_chunk_size("1") do
      assert_equal([["\u3042", "\u3044\n\u3046", "\u3048\n"]],
                   CSV.parse("\u3042,\u3044\n\u3046,\u3048\n", row_sep: ""))
    end
  end

  def test_empty_string_with_non_ascii_compatible_encoding
    ["UTF-16BE", "UTF-16LE", "UTF-32BE", "UTF-32LE"].each do |encoding|
      with_chunk_size("1") do
        data = "a,b\n1,2\n".encode(encoding)
        rows = [["a", "b\n1", "2\n"]].collect do |row|
          row.collect {|field| field.encode(encoding)}
        end
        assert_equal(rows,
                     CSV.parse(data, row_sep: "", encoding: encoding),
                     encoding)
        Tempfile.open(["csv-", ".csv"]) do |file|
          file.binmode
          file.print(data)
          file.close
          assert_equal(rows,
                       CSV.read(file, row_sep: "", encoding: encoding),
                       encoding)
          foreach_rows = []
          CSV.foreach(file, row_sep: "", encoding: encoding) do |row|
            foreach_rows << row
          end
          assert_equal(rows, foreach_rows, encoding)
        end
      end
    end
  end

  def test_empty_string_with_string_io
    data = "a,b\n1,2\n"
    rows = CSV.parse(data, row_sep: "")
    assert_equal(rows, CSV.read(StringIO.new(data), row_sep: ""))
    assert_equal(rows, read_by_foreach(StringIO.new(data)))
  end

  def test_empty_string_with_file
    data = "a,b\n1,2\n"
    rows = CSV.parse(data, row_sep: "")
    Tempfile.open(["csv-", ".csv"]) do |file|
      file.binmode
      file.print(data)
      file.close
      assert_equal(rows, CSV.read(file, row_sep: ""))
      assert_equal(rows, read_by_foreach(file))
    end
  end

  def test_empty_string_with_file_and_chunk_size
    data = "a,b\n1,2\n"
    rows = CSV.parse(data, row_sep: "")
    Tempfile.open(["csv-", ".csv"]) do |file|
      file.binmode
      file.print(data)
      file.close
      with_chunk_size("1") do
        assert_equal(rows, CSV.read(file, row_sep: ""))
        assert_equal(rows, read_by_foreach(file))
      end
    end
  end

  def test_empty_string_generate
    data = CSV.generate(row_sep: "") do |csv|
      csv << ["a", "b"]
      csv << ["c", "d"]
    end
    assert_equal([["a", "bc", "d"]],
                 CSV.parse(data, row_sep: ""))
  end

  private
  def read_by_foreach(input)
    rows = []
    CSV.foreach(input, row_sep: "") do |row|
      rows << row
    end
    rows
  end
end
