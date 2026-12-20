# -*- coding: utf-8 -*-
# frozen_string_literal: false

require_relative "../helper"

class TestCSVParseColumnSeparator < Test::Unit::TestCase
  extend DifferentOFS

  def test_comma
    assert_equal([["a", "b", nil, "d"]],
                 CSV.parse("a,b,,d", col_sep: ","))
  end

  def test_space
    assert_equal([["a", "b", nil, "d"]],
                 CSV.parse("a b  d", col_sep: " "))
  end

  def test_tab
    assert_equal([["a", "b", nil, "d"]],
                 CSV.parse("a\tb\t\td", col_sep: "\t"))
  end

  def test_multiple_characters_include_sub_separator
    assert_equal([["a b", nil, "d"]],
                 CSV.parse("a b    d", col_sep: "  "))
  end

  def test_multiple_characters_leading_empty_fields
    data = <<-CSV
<=><=>A<=>B<=>C
1<=>2<=>3
    CSV
    assert_equal([
                   [nil, nil, "A", "B", "C"],
                   ["1", "2", "3"],
                 ],
                 CSV.parse(data, col_sep: "<=>"))
  end

  def test_multiple_characters_sub_separator_at_value_start
    assert_equal([["\"", ":a"]],
                 CSV.parse(%Q{"""":::a\n}, col_sep: "::"))
  end

  def test_multiple_characters_first_character_before_separator
    assert_equal([["a<", "b<<", "\""]],
                 CSV.parse(%Q{a<<=>b<<<=>""""\n}, col_sep: "<=>"))
  end

  def test_multiple_characters_strip_line_over_chunks
    assert_multiple_characters_line_over_chunks(strip: true)
  end

  def test_multiple_characters_liberal_parsing_line_over_chunks
    assert_multiple_characters_line_over_chunks(liberal_parsing: true)
  end

  def test_multiple_characters_quoted_new_line_line
    IO.pipe do |input, output|
      output << %Q{"a\nb"::c\nd::e\n}
      output.close
      csv = CSV.new(input, col_sep: "::", row_sep: "\n")
      assert_equal([
                     [["a\nb", "c"], %Q{"a\nb"::c\n}],
                     [["d", "e"], "d::e\n"],
                   ],
                   [
                     [csv.shift, csv.line],
                     [csv.shift, csv.line],
                   ])
    end
  end

  private
  def assert_multiple_characters_line_over_chunks(**options)
    # The second line is split by the boundary of 8 KiB chunks.
    long_value = "x" * 8190
    data = "a::b\n#{long_value}::d\ne::f\n"
    IO.pipe do |input, output|
      # Write in another thread because data is larger than the pipe
      # buffer.
      writer = Thread.new do
        output.write(data)
        output.close
      end
      csv = CSV.new(input, col_sep: "::", row_sep: "\n", **options)
      rows = 3.times.collect do
        [csv.shift, csv.line]
      end
      writer.join
      assert_equal([
                     [["a", "b"], "a::b\n"],
                     [[long_value, "d"], "#{long_value}::d\n"],
                     [["e", "f"], "e::f\n"],
                   ],
                   rows)
    end
  end
end
