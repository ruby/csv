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

  def test_two_character_separator_across_chunk_boundary
    row_sep = "\r\n"
    chunk = 8
    head = "x" * (chunk - 1)
    quoted = "y" * (chunk - 2)
    opened = head + row_sep + "\"" + quoted + row_sep + "admin,true" + row_sep
    closed = opened + "\"" + row_sep
    plain = head + row_sep + "b,\"c\"" + row_sep
    with_chunk_size(chunk.to_s) do
      error = assert_raise(CSV::MalformedCSVError) do
        CSV.parse(opened, row_sep: row_sep)
      end
      assert_match(/Unclosed quoted field/, error.message)
      assert_equal([[head],
                    [quoted + row_sep + "admin,true" + row_sep]],
                   CSV.parse(closed, row_sep: row_sep))
      assert_equal([[head], ["b", "c"]],
                   CSV.parse(plain, row_sep: row_sep))
    end

    file = Tempfile.new(["row-sep", ".csv"])
    begin
      file.binmode
      file.write(("x" * 8191) + row_sep + "\"" + ("y" * 8190) + row_sep +
                 "admin,true" + row_sep + "\"" + row_sep)
      file.close
      rows = []
      CSV.foreach(file.path, row_sep: row_sep) {|row| rows << row }
      assert_equal(2, rows.size)
      assert_equal(8191, rows[0][0].bytesize)
      assert_equal(8204, rows[1][0].bytesize)
    ensure
      file.close!
    end
  end
end
