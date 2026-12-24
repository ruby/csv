#!/usr/bin/env ruby

require "stringio"

$VERBOSE = true
# For pattern matching in Ruby 2.7.
Warning[:experimental] = false if Warning.respond_to?(:[]=)

# Not a StandardError so that "rescue => error" doesn't hide it.
class WarningError < Exception
end

module WarningAsError
  def warn(message, *args)
    super
    # Warnings captured by capture_output are expected.
    return if $stderr.is_a?(StringIO)
    options = args.last
    return if options.is_a?(Hash) and options[:category] == :experimental
    raise WarningError, "Treat warning as error:\n#{message}"
  end
  ruby2_keywords(:warn) if respond_to?(:ruby2_keywords, true)
end
Warning.extend(WarningAsError)

$LOAD_PATH.unshift("test")
$LOAD_PATH.unshift("test/lib")
$LOAD_PATH.unshift("lib")

Dir.glob("test/csv/**/*test_*.rb") do |test_rb|
  # Ensure we only load syntax that we can handle
  next if RUBY_VERSION < "2.7" && test_rb.end_with?("test_patterns.rb")

  require File.expand_path(test_rb)
end
