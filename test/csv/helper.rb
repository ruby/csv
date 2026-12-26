require "tempfile"
require "test/unit"

require "csv"

require_relative "../lib/with_different_ofs"

module CSVHelper
  def with_chunk_size(chunk_size)
    chunk_size_keep = ENV["CSV_PARSER_SCANNER_TEST_CHUNK_SIZE"]
    begin
      ENV["CSV_PARSER_SCANNER_TEST_CHUNK_SIZE"] = chunk_size
      yield
    ensure
      ENV["CSV_PARSER_SCANNER_TEST_CHUNK_SIZE"] = chunk_size_keep
    end
  end

  def with_verbose(verbose)
    original = $VERBOSE
    begin
      $VERBOSE = verbose
      yield
    ensure
      $VERBOSE = original
    end
  end

  def with_default_internal(encoding)
    original = Encoding.default_internal
    begin
      with_verbose(false) do
        Encoding.default_internal = encoding
      end
      yield
    ensure
      with_verbose(false) do
        Encoding.default_internal = original
      end
    end
  end

  def ractor_available?
    return false unless respond_to?(:ractor)
    # Tests that use Ractor sometimes hang with Ruby 3.0.
    return false if RUBY_VERSION.start_with?("3.0.")
    # Ractor isn't scheduled on Windows with Ruby < 4.1. Tests that use
    # Ractor hang on Windows with Ruby 4.0. Ruby 4.1 uses the same
    # scheduler as POSIX on Windows: https://github.com/ruby/ruby/commit/90e729c9bc
    return false if Gem.win_platform? and RUBY_VERSION.start_with?("4.0.")
    true
  end
end

class Ractor
  alias value take unless method_defined? :value
end if defined?(Ractor)
