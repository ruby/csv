# -*- coding: utf-8 -*-
# frozen_string_literal: false

require "timeout"
require_relative "../helper"

class TestCSVParseStrip < Test::Unit::TestCase
  extend DifferentOFS

  def test_both
    assert_equal(["a", "b"],
                 CSV.parse_line(%Q{  a  ,  b  }, strip: true))
  end

  def test_left
    assert_equal(["a", "b"],
                 CSV.parse_line(%Q{  a,  b}, strip: true))
  end

  def test_right
    assert_equal(["a", "b"],
                 CSV.parse_line(%Q{a  ,b  }, strip: true))
  end

  def test_middle
    assert_equal(["a b"],
                 CSV.parse_line(%Q{a b}, strip: true))
  end

  def test_quoted
    assert_equal(["  a  ", "  b  "],
                 CSV.parse_line(%Q{"  a  ","  b  "}, strip: true))
  end

  def test_liberal_parsing
    assert_equal(["  a  ", "b", "  c  ", "  d  "],
                 CSV.parse_line(%Q{"  a  ",  b  ,  "  c  ","  d  "  },
                                strip: true,
                                liberal_parsing: true))
  end

  def test_string
    assert_equal(["a", " b"],
                 CSV.parse_line(%Q{  a  , " b"  },
                                strip: " "))
  end

  def test_no_quote
    assert_equal(["  a  ", "  b  "],
                 CSV.parse_line(%Q{"  a  ",  b  },
                                strip: %Q{"},
                                quote_char: nil))
  end

  def test_no_quote_all_strip
    assert_equal([],
                 CSV.parse_line("     ",
                                strip: " ",
                                quote_char: nil))
    assert_equal([nil, nil],
                 CSV.parse_line("   ,   ",
                                strip: " ",
                                quote_char: nil))
  end

  def test_no_quote_multibyte
    assert_equal(["a　b", "c"],
                 CSV.parse_line("　　a　b　　,　c　",
                                strip: "　",
                                quote_char: nil))
  end

  def test_no_quote_utf16
    line = "  a  ,  b  ".encode("UTF-16BE")
    assert_equal(["a".encode("UTF-16BE"), "b".encode("UTF-16BE")],
                 CSV.parse_line(line,
                                strip: " ",
                                quote_char: nil,
                                encoding: "UTF-16BE"))
  end

  def test_no_quote_shift_jis
    line = "\\\\表\\\\".encode("Shift_JIS")
    assert_equal(["表".encode("Shift_JIS")],
                 CSV.parse_line(line,
                                strip: "\\",
                                quote_char: nil,
                                encoding: "Shift_JIS"))
  end

  def test_no_quote_ascii_8bit
    line = "  a  ,  b  ".b
    assert_equal(["a".b, "b".b],
                 CSV.parse_line(line,
                                strip: " ",
                                quote_char: nil,
                                encoding: "ASCII-8BIT"))
  end

  def test_no_quote_large_padded_field
    padding = " " * 200_000
    line = "#{padding}a#{padding}"
    result = Timeout.timeout(5) do
      CSV.parse_line(line,
                     strip: " ",
                     quote_char: nil)
    end
    assert_equal(["a"], result)
  end

  def test_do_not_strip_cr
    assert_equal([
                   ["a", "b "],
                   ["a", "b "],
                 ],
                 CSV.parse(%Q{"a" ,"b " \r} +
                           %Q{"a" ,"b " \r},
                           strip: true))
  end

  def test_do_not_strip_lf
    assert_equal([
                   ["a", "b "],
                   ["a", "b "],
                 ],
                 CSV.parse(%Q{"a" ,"b " \n} +
                           %Q{"a" ,"b " \n},
                           strip: true))
  end

  def test_do_not_strip_crlf
    assert_equal([
                   ["a", "b "],
                   ["a", "b "],
                 ],
                 CSV.parse(%Q{"a" ,"b " \r\n} +
                           %Q{"a" ,"b " \r\n},
                           strip: true))
  end

  def test_col_sep_incompatible_true
    message = "The provided strip (true) and " \
              "col_sep (\\t) options are incompatible."
    assert_raise_with_message(ArgumentError, message) do
      CSV.parse_line(%Q{"a"\t"b"\n},
                     col_sep: "\t",
                     strip: true)
    end
  end

  def test_col_sep_incompatible_string
    message = "The provided strip (\\t) and " \
              "col_sep (\\t) options are incompatible."
    assert_raise_with_message(ArgumentError, message) do
      CSV.parse_line(%Q{"a"\t"b"\n},
                     col_sep: "\t",
                     strip: "\t")
    end
  end

  def test_col_sep_compatible_string
    assert_equal(
      ["a", "b"],
      CSV.parse_line(%Q{\va\tb\v\n},
                     col_sep: "\t",
                     strip: "\v")
    )
  end
end
