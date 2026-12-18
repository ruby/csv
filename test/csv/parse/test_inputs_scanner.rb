require_relative "../helper"

class TestCSVParseInputsScanner < Test::Unit::TestCase
  include CSVHelper

  def test_scan_keep_nested_back
    input = CSV::Parser::UnoptimizedStringIO.new("abcdef")
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             nil)
    scanner.keep_start
    assert_equal("abc", scanner.scan_all(/[a-c]+/))
    scanner.keep_start
    assert_equal("def", scanner.scan_all(/[d-f]+/))
    scanner.keep_back
    scanner.keep_back
    assert_equal("abcdef", scanner.scan_all(/[a-f]+/))
  end

  def test_scan_keep_over_chunks_nested_back
    input = CSV::Parser::UnoptimizedStringIO.new("abcdefghijklmnl")
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             nil,
                                             chunk_size: 2)
    scanner.keep_start
    assert_equal("abc", scanner.scan_all(/[a-c]+/))
    scanner.keep_start
    assert_equal("def", scanner.scan_all(/[d-f]+/))
    scanner.keep_back
    scanner.keep_back
    assert_equal("abcdefg", scanner.scan_all(/[a-g]+/))
  end

  def test_scan_keep_over_chunks_nested_drop_back
    input = CSV::Parser::UnoptimizedStringIO.new("abcdefghijklmnl")
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             nil,
                                             chunk_size: 3)
    scanner.keep_start
    assert_equal("ab", scanner.scan(/../))
    scanner.keep_start
    assert_equal("c", scanner.scan(/./))
    assert_equal("d", scanner.scan(/./))
    scanner.keep_drop
    scanner.keep_back
    assert_equal("abcdefg", scanner.scan_all(/[a-g]+/))
  end

  def test_each_line_keep_over_chunks_multibyte
    input = CSV::Parser::UnoptimizedStringIO.new("ab\n\u{3000}a\n")
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             nil,
                                             chunk_size: 1)
    each_line = scanner.each_line("\n")
    assert_equal("ab\n", each_line.next)
    scanner.keep_start
    assert_equal("\u{3000}a\n", each_line.next)
    scanner.keep_back
    assert_equal("\u{3000}a\n", scanner.scan_all(/[^,]+/))
  end

  def test_each_line_keep_back_after_split_row_separator
    input = CSV::Parser::UnoptimizedStringIO.new("a\r\nbcd\r\n")
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             "\r\n",
                                             chunk_size: 2)
    each_line = scanner.each_line("\r\n")
    assert_equal("a\r\n", each_line.next)
    scanner.keep_start
    assert_equal("bcd\r\n", each_line.next)
    scanner.keep_back
    assert_equal("bcd\r\n", scanner.scan_all(/.+/m))
  end

  def test_each_line_keep_over_chunks_fit_chunk_size
    input = CSV::Parser::UnoptimizedStringIO.new("\na")
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             nil,
                                             chunk_size: 1)
    each_line = scanner.each_line("\n")
    assert_equal("\n", each_line.next)
    scanner.keep_start
    assert_equal("a", each_line.next)
    scanner.keep_back
  end

  def test_scan_invalid_next_chunk
    input = CSV::Parser::UnoptimizedStringIO.new("ab\n\xFF\n".b.force_encoding("UTF-8"))
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             "\n",
                                             chunk_size: 3)
    assert_equal("ab\n", scanner.scan(/ab\n/))
    assert_raise(CSV::Parser::InvalidEncoding) do
      scanner.scan_all(/[^\n]+/)
    end
    assert_nil(scanner.scan_all(/[^\n]+/))
  end

  def test_scan_invalid_next_chunk_keep_back
    input = CSV::Parser::UnoptimizedStringIO.new("ab\n\xFF\ncd\n".b.force_encoding("UTF-8"))
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             "\n",
                                             chunk_size: 3)
    scanner.keep_start
    assert_equal("ab\n", scanner.scan(/ab\n/))
    scanner.keep_back
    assert_equal("ab\n", scanner.scan(/ab\n/))
    assert_raise(CSV::Parser::InvalidEncoding) do
      scanner.scan_all(/[^\n]+/)
    end
  end

  def test_scan_invalid_next_chunk_keep_back_buffer
    input = CSV::Parser::UnoptimizedStringIO.new("abc\n\xFF\n".b.force_encoding("UTF-8"))
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             "\n",
                                             chunk_size: 2)
    scanner.keep_start
    assert_equal("abc", scanner.scan_all(/[a-c]+/))
    assert_equal("\n", scanner.scan(/\n/))
    scanner.keep_back
    assert_equal(["abc", "\n"],
                 [scanner.scan_all(/[a-c]+/), scanner.scan(/\n/)])
    assert_raise(CSV::Parser::InvalidEncoding) do
      scanner.scan_all(/[^\n]+/)
    end
  end

  def test_scan_invalid_next_chunk_split_row_separator
    input = CSV::Parser::UnoptimizedStringIO.new("ab\r\n\xFF\r\n".b.force_encoding("UTF-8"))
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             "\r\n",
                                             chunk_size: 3)
    scanner.keep_start
    assert_equal(["ab", "\r", "\n"],
                 [scanner.scan(/ab/), scanner.scan(/\r/), scanner.scan(/\n/)])
    assert_equal("ab\r\n", scanner.keep_end)
    assert_raise(CSV::Parser::InvalidEncoding) do
      scanner.scan_all(/[^\r]+/)
    end
  end

  def test_scan_after_invalid_next_chunk
    input = CSV::Parser::UnoptimizedStringIO.new("ab\n\xFF\n".b.force_encoding("UTF-8"))
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             "\n",
                                             chunk_size: 3)
    assert_equal("ab\n", scanner.scan(/ab\n/))
    assert_raise(CSV::Parser::InvalidEncoding) do
      scanner.scan(/\n/)
    end
  end

  def test_invalid_first_chunk_with_multi_character_row_separator
    input = CSV::Parser::UnoptimizedStringIO.new("\xFFb\r\n".b.force_encoding("UTF-8"))
    assert_raise(CSV::Parser::InvalidEncoding) do
      CSV::Parser::InputsScanner.new([input],
                                     Encoding::UTF_8,
                                     "\r\n",
                                     chunk_size: 3)
    end
  end

  def test_scan_invalid_next_chunk_not_starting_with_row_separator_rest
    input = CSV::Parser::UnoptimizedStringIO.new("ab\rc\xFF\r\n".b.force_encoding("UTF-8"))
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             "\r\n",
                                             chunk_size: 3)
    assert_equal(["ab", "\r"], [scanner.scan(/ab/), scanner.scan(/\r/)])
    assert_raise(CSV::Parser::InvalidEncoding) do
      scanner.scan(/\n/)
    end
  end

  def test_scan_invalid_next_chunk_split_long_row_separator
    input = CSV::Parser::UnoptimizedStringIO.new("ab<|>\xFF<|>".b.force_encoding("UTF-8"))
    scanner = CSV::Parser::InputsScanner.new([input],
                                             Encoding::UTF_8,
                                             "<|>",
                                             chunk_size: 4)
    assert_equal(["ab", "<|", ">"],
                 [scanner.scan(/ab/), scanner.scan(/<\|/), scanner.scan(/>/)])
    assert_raise(CSV::Parser::InvalidEncoding) do
      scanner.scan_all(/[^<]+/)
    end
  end
end
