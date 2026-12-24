# frozen_string_literal: true

require_relative "input_record_separator"
require_relative "row"

class CSV
  # Note: Don't use this class directly. This is an internal class.
  class Writer
    #
    # A CSV::Writer receives an output, prepares the header, format and output.
    # It allows us to write new rows in the object and rewind it.
    #
    attr_reader :lineno
    attr_reader :headers

    def initialize(output, options)
      @output = output
      @options = options
      @lineno = 0
      @fields_converter = nil
      prepare
      if @options[:write_headers] and @headers
        self << @headers
      end
      @fields_converter = @options[:fields_converter]
    end

    #
    # Adds a new row
    #
    def <<(row)
      case row
      when Row
        row = row.fields
      when Hash
        row = @headers.collect {|header| row[header]}
      end

      @headers ||= row if @use_headers
      @lineno += 1

      if @fields_converter
        row = @fields_converter.convert(row, nil, lineno)
      end

      i = -1
      converted_row = row.collect do |field|
        i += 1
        quote(field, i)
      end
      line = converted_row.join(@column_separator) + @row_separator
      if @output_encoding
        line = line.encode(@output_encoding)
      end
      @output << line

      self
    end

    #
    # Winds back to the beginning
    #
    def rewind
      @lineno = 0
      @headers = nil if @options[:headers].nil?
    end

    private
    def prepare
      prepare_encoding
      prepare_header
      prepare_format
      prepare_output
    end

    def prepare_encoding
      @encoding = @options[:encoding]
      return if @encoding != Encoding::US_ASCII
      return if @options[:force_encoding]

      [
        @options[:column_separator],
        @options[:row_separator],
        @options[:quote_character],
      ].each do |separator|
        separator = separator.to_s
        next if separator.ascii_only?
        next unless separator.encoding.ascii_compatible?
        @encoding = separator.encoding
        break
      end
    end

    def prepare_header
      headers = @options[:headers]
      case headers
      when Array
        @headers = headers
        @use_headers = true
      when String
        @headers = CSV.parse_line(headers,
                                  col_sep: @options[:column_separator],
                                  row_sep: @options[:row_separator],
                                  quote_char: @options[:quote_character])
        @use_headers = true
      when true
        @headers = nil
        @use_headers = true
      else
        @headers = nil
        @use_headers = false
      end
      return unless @headers

      converter = @options[:header_fields_converter]
      @headers = converter.convert(@headers, nil, 0, [])
      @headers.each do |header|
        header.freeze if header.is_a?(String)
      end
    end

    def prepare_force_quotes_fields(force_quotes)
      @force_quotes_fields = {}
      force_quotes.each do |name_or_index|
        case name_or_index
        when Integer
          index = name_or_index
          @force_quotes_fields[index] = true
        when String, Symbol
          name = name_or_index.to_s
          if @headers.nil?
            message = ":headers is required when you use field name " +
                      "in :force_quotes: " +
                      "#{name_or_index.inspect}: #{force_quotes.inspect}"
            raise ArgumentError, message
          end
          index = @headers.index do |header|
            header = header.to_s if header.is_a?(Symbol)
            header == name
          end
          next if index.nil?
          @force_quotes_fields[index] = true
        else
          message = ":force_quotes element must be " +
                    "field index or field name: " +
                    "#{name_or_index.inspect}: #{force_quotes.inspect}"
          raise ArgumentError, message
        end
      end
    end

    def prepare_format
      @column_separator = @options[:column_separator].to_s.encode(@encoding)
      row_separator = @options[:row_separator]
      if row_separator == :auto
        @row_separator = InputRecordSeparator.value.encode(@encoding)
      else
        @row_separator = row_separator.to_s.encode(@encoding)
      end
      prepare_quote_character
      force_quotes = @options[:force_quotes]
      if @quote_character.nil? and force_quotes
        message = ":force_quotes can't be used with quote_char: nil"
        raise ArgumentError, message
      end
      if force_quotes.is_a?(Array)
        prepare_force_quotes_fields(force_quotes)
        @force_quotes = false
      elsif force_quotes
        @force_quotes_fields = nil
        @force_quotes = true
      else
        @force_quotes_fields = nil
        @force_quotes = false
      end
      if @quote_character and not @force_quotes
        quotable_characters = [
          "\r".encode(@encoding),
          "\n".encode(@encoding),
          *@column_separator.chars,
          *@row_separator.chars,
          @quote_character,
        ].uniq
        escaped_quotable_characters =
          quotable_characters.collect {|character| Regexp.escape(character)}
        @quotable_pattern =
          Regexp.new("[".encode(@encoding) +
                     escaped_quotable_characters.join +
                     "]".encode(@encoding))
      end
      @quote_empty = @options.fetch(:quote_empty, true)
    end

    def prepare_quote_character
      @quote_character = @options[:quote_character]
      return if @quote_character.nil?

      @quote_character = @quote_character.to_s.encode(@encoding)
      if @quote_character.length != 1
        message = ":quote_char has to be nil or a single character String"
        raise ArgumentError, message
      end
      # A pair of backslashes in a String#gsub replacement writes just one.
      @quote_repetitions = @quote_character.ord == "\\".ord ? 4 : 2
    end

    def prepare_output
      @output_encoding = nil
      return unless @output.is_a?(StringIO)

      output_encoding = @output.internal_encoding || @output.external_encoding
      if @encoding != output_encoding
        if @options[:force_encoding]
          @output_encoding = output_encoding
        else
          compatible_encoding = Encoding.compatible?(@encoding, output_encoding)
          if compatible_encoding
            @output.set_encoding(compatible_encoding)
            @output.seek(0, IO::SEEK_END)
          end
        end
      end
    end

    # The separators and the quotable pattern are in @encoding, so a field
    # in another encoding (such as UTF-8 fields written as UTF-16) can't be
    # matched or joined with them when @encoding isn't ASCII-compatible.
    # Transcode such fields first. ASCII-compatible encodings don't need
    # this: the output conversion in #<< handles them.
    def encode_field(field)
      field = String(field)
      if @encoding and not @encoding.ascii_compatible? and
         field.valid_encoding?
        field.encode(@encoding)
      else
        field
      end
    end

    def quote_field(field)
      field = encode_field(field)
      encoded_quote_character = @quote_character.encode(field.encoding)
      encoded_quote_character +
        field.gsub(encoded_quote_character,
                   encoded_quote_character * @quote_repetitions) +
        encoded_quote_character
    end

    def quote(field, i)
      field = encode_field(field) unless field.nil?

      # Fields aren't quoted without a quote character even if they
      # have separators.
      return String(field) if @quote_character.nil?

      if @force_quotes
        quote_field(field)
      elsif @force_quotes_fields and @force_quotes_fields[i]
        quote_field(field)
      else
        if field.nil?  # represent +nil+ fields as empty unquoted fields
          ""
        else
          field = String(field)  # Stringify fields
          if @quote_empty and field.empty?
            # represent empty fields as empty quoted fields
            quote_field(field)
          elsif not field.valid_encoding?
            # We can't use @quotable_pattern for an invalid byte sequence.
            # Quote it because it may have separators.
            quote_field(field)
          elsif @quotable_pattern.match?(field)
            quote_field(field)
          else
            field  # unquoted field
          end
        end
      end
    end
  end
end
