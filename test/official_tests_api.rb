# frozen_string_literal: true

require 'json'
require 'base64'

##
# An API for the official NestedText test suite (v3.8+).
#
# The v3.8 test suite uses a single tests.json file with base64-encoded inputs,
# replacing the previous per-directory structure. This API reads that file and
# provides load test cases for use in official_test.rb.
#
# See: https://github.com/KenKundert/nestedtext_tests
module NestedTextOfficialTests
  TESTS_JSON = File.expand_path('official_tests/tests.json', __dir__).freeze
  private_constant :TESTS_JSON

  def self.load_test_cases
    raw = JSON.parse(File.read(TESTS_JSON), max_nesting: false)
    raw.fetch('load_tests').map { |name, data| LoadTestCase.new(name, data) }
  end

  def self.select_load_success(cases)
    cases.select(&:success?)
  end

  def self.select_load_error(cases)
    cases.select(&:error?)
  end

  class LoadTestCase
    attr_reader :name, :encoding

    def initialize(name, data)
      @name = name
      # load_in is always base64-encoded raw bytes
      @input_bytes = Base64.strict_decode64(data.fetch('load_in'))
      @load_out = data['load_out']       # nil for error tests
      @load_err = data.fetch('load_err') # {} for success tests, non-empty for errors
      @encoding = data.fetch('encoding', 'utf-8')
    end

    def success?
      @load_err.empty?
    end

    def error?
      !@load_err.empty?
    end

    # The expected output value for success tests.
    def expected_output
      @load_out
    end

    # The expected error attributes for error tests. Only fields that are
    # present in the test data should be asserted (colno may be absent).
    def expected_error
      @load_err
    end

    # Returns the input as a UTF-8 string, ready for NestedText.load.
    # Raises Encoding::InvalidByteSequenceError or similar if bytes are not
    # valid UTF-8 after BOM stripping (the library handles this case).
    def input_string
      @input_bytes.force_encoding('UTF-8')
    end

    # Returns raw input bytes (ASCII_8BIT encoding).
    def input_bytes
      @input_bytes
    end
  end
end
