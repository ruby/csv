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

  def test_auto_row_separator_ignores_quoted_cr
    assert_equal(["a\rb"], CSV.parse_line(CSV.generate_line(["a\rb"])))
    csv = CSV.generate { |out| out << ["a\rb", "c"] << ["d", "e"] }
    assert_equal([["a\rb", "c"], ["d", "e"]], CSV.parse(csv))
    assert_equal([["a\rb", "c"], ["d", "e"]],
                 CSV.parse("\"a\rb\",c\nd,e\n"))
    assert_equal([["a\nb"], ["c"]],
                 CSV.parse("\"a\nb\"\rc\r"))
  end
end
