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

  def test_empty_row_separator_is_one_row
    assert_equal([["foo", "0bar", "1baz", "2"]],
                 CSV.parse("foo,0bar,1baz,2", row_sep: ""))
    source = CSV.generate(row_sep: "") do |csv|
      csv << ["a", "b\n1", "2"]
    end
    assert_equal([["a", "b\n1", "2"]], CSV.parse(source, row_sep: ""))
    with_chunk_size("1") do
      assert_equal([["a", "b\n1", "2"]], CSV.parse(source, row_sep: ""))
    end
    assert_equal([["a", "b\n1", "2\n"]],
                 CSV.parse("a,b\n1,2\n", row_sep: ""))
    assert_equal([["foo", "0bar", "1"]],
                 CSV.parse("foo,0bar,1", row_sep: nil))
  end
end
