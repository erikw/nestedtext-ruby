# frozen_string_literal: true

require 'nestedtext/parser'
require 'nestedtext/errors_internal'

require 'stringio'

module NestedText
  # UTF-8 BOM as a binary string for reliable detection regardless of input encoding.
  UTF8_BOM = "\xEF\xBB\xBF".b.freeze
  private_constant :UTF8_BOM

  # Decode a NestedText string to Ruby objects.
  #
  # @param ntstring [String] The string containing NestedText to be decoded.
  # @param top_class [String] Force the top level returned object to be of this type.
  #                           Supported values are `Object`, `Array`, `Hash` and `String`.
  # @param strict [Boolean] If strict mode should be used.
  #
  # @return [Object, nil] The parsed object.
  # @raise [NestedText::Error] if anything went wrong.
  def self.load(ntstring, top_class: Object, strict: false)
    raise Errors::WrongInputTypeError.new([String], ntstring) unless ntstring.nil? || ntstring.is_a?(String)

    ntstring = prepare_string_input(ntstring) unless ntstring.nil?
    Parser.new(StringIO.new(ntstring), top_class, strict: strict).parse
  end

  # Decode a NestedText stored in a given file.
  #
  # @param filename [String] The file path to read NestedText to decode from.
  # @param top_class [String] Force the top level returned object to be of this type.
  #                           Supported values are `Object`, `Array`, `Hash` and `String`.
  # @param strict [Boolean] If strict mode should be used.
  #
  # @return [Object, nil] The parsed object.
  # @raise [NestedText::Error] if anything went wrong.
  # @raise [IOError] on issue opening `filename` for reading in text mode.
  def self.load_file(filename, top_class: Object, strict: false)
    raise Errors::WrongInputTypeError.new([String], filename) unless !filename.nil? && filename.is_a?(String)

    # Read in binary mode to handle BOM detection; we manually ensure UTF-8.
    raw = File.binread(filename)
    ntstring = prepare_string_input(raw)
    Parser.new(StringIO.new(ntstring), top_class, strict: strict).parse
  end

  # Strips a UTF-8 BOM if present, validates UTF-8 encoding, normalizes line
  # endings (CR-only and CRLF → LF), and returns a clean UTF-8 String ready
  # for the parser.
  def self.prepare_string_input(str)
    binary = str.b
    binary = binary.delete_prefix(UTF8_BOM)
    raise_invalid_utf8_error(binary) unless binary.force_encoding('UTF-8').valid_encoding?

    # Normalize CR-only and CRLF line endings to LF so the scanner's
    # IO#gets (which splits on \n) works correctly for all platforms.
    binary.force_encoding('UTF-8').gsub(/\r\n?/, "\n")
  end
  private_class_method :prepare_string_input

  # Scans binary bytes to find the first invalid UTF-8 sequence, then raises a
  # ParseError with the correct lineno and colno.
  def self.raise_invalid_utf8_error(binary)
    bytes = binary.bytes
    lineno, line_start, i = scan_for_invalid_utf8(bytes)
    colno = i - line_start
    line_end = bytes.index(0x0A, i) || bytes.length
    line_content = bytes[line_start...line_end].pack('C*')
                                               .force_encoding('UTF-8')
                                               .encode('UTF-8', invalid: :replace, undef: :replace)
    raise Errors::ParseEncodingError.new(line_content, lineno, colno)
  end
  private_class_method :raise_invalid_utf8_error

  # Returns [lineno, line_start, i] where i is the position of the first
  # invalid byte.
  def self.scan_for_invalid_utf8(bytes)
    lineno = 0
    line_start = 0
    i = 0
    while i < bytes.length
      byte = bytes[i]
      seq_len = utf8_sequence_length(byte)
      break unless seq_len && valid_utf8_continuation?(bytes, i, seq_len)

      if byte == 0x0A
        lineno += 1
        line_start = i + 1
      end
      i += seq_len
    end
    [lineno, line_start, i]
  end
  private_class_method :scan_for_invalid_utf8

  # Returns the expected byte-sequence length for a UTF-8 start byte, or nil if invalid.
  def self.utf8_sequence_length(byte)
    if byte < 0x80 then 1             # 0x00–0x7F: ASCII
    elsif byte < 0xC2 then nil        # 0x80–0xC1: continuation or overlong (invalid start)
    elsif byte < 0xE0 then 2          # 0xC2–0xDF: 2-byte sequence
    elsif byte < 0xF0 then 3          # 0xE0–0xEF: 3-byte sequence
    elsif byte < 0xF8 then 4          # 0xF0–0xF7: 4-byte sequence
      # 0xF8–0xFF: invalid
    end
  end
  private_class_method :utf8_sequence_length

  # Checks that the continuation bytes following a multi-byte start are valid.
  def self.valid_utf8_continuation?(bytes, start, seq_len)
    (1...seq_len).all? do |j|
      k = start + j
      k < bytes.length && (bytes[k] & 0xC0) == 0x80
    end
  end
  private_class_method :valid_utf8_continuation?
end
