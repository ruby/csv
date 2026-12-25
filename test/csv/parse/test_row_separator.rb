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

  def test_multiple_characters_part_in_unquoted_value
    data = %Q{a|b,"say ""hi"""|\n|c,"x\ny"|\n}
    with_chunk_size("1") do
      assert_equal([["a|b", "say \"hi\""], ["|c", "x\ny"]],
                   CSV.parse(data, row_sep: "|\n"))
    end
  end

  def test_multiple_characters_part_in_unquoted_value_not_first
    assert_equal([["\"", "c<d"], ["\"", "c>d"]],
                 CSV.parse(%Q{"""",c<d<>"""",c>d<>}, row_sep: "<>"))
  end

  def test_multiple_characters_consecutive_in_unquoted_value
    with_chunk_size("1") do
      assert_equal([["a||b", "\""], ["c", "d||"]],
                   CSV.parse(%Q{a||b,""""|\nc,d|||\n}, row_sep: "|\n"))
    end
  end

  def test_multiple_characters_three_characters_over_chunks
    long_value = "x" * 8189
    Tempfile.open(["csv-", ".csv"], binmode: true) do |file|
      file.write("a,#{long_value}ENDc,dEND")
      file.rewind
      assert_equal([["a", long_value], ["c", "d"]],
                   CSV.parse(file, row_sep: "END"))
    end
  end

  def test_multiple_characters_no_quote_over_chunks
    long_value = "x" * 8189
    Tempfile.open(["csv-", ".csv"], binmode: true) do |file|
      file.write("a,#{long_value}\r\n\r\nc,d\r\n\r\n")
      file.rewind
      assert_equal([["a", long_value], ["c", "d"]],
                   CSV.parse(file, row_sep: "\r\n\r\n", quote_char: nil))
    end
  end

  def test_multiple_characters_repeating_over_chunks
    long_value = "x" * 8188
    Tempfile.open(["csv-", ".csv"], binmode: true) do |file|
      file.write("a,#{long_value}----c,d---")
      file.rewind
      assert_equal([["a", long_value], ["-c", "d"]],
                   CSV.parse(file, row_sep: "---"))
    end
  end
end
