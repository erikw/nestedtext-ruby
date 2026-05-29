# frozen_string_literal: true

require 'test_helper'

require_relative 'official_tests_api'

# Override - Separate command name from internal tests, so that SimpleCov can distinguish and merge the total coverage.
SimpleCov.command_name 'test:official'

class OfficialTest < Minitest::Test
  cases = NestedTextOfficialTests.load_test_cases

  NestedTextOfficialTests.select_load_success(cases).each do |caze|
    define_method("test_load_success_#{caze.name}") do
      result = NestedText.load(caze.input_string, strict: true)
      exp = caze.expected_output
      if exp.nil?
        assert_nil result
      else
        assert_equal exp, result
      end
    end
  end

  NestedTextOfficialTests.select_load_error(cases).each do |caze|
    define_method("test_load_error_#{caze.name}") do
      exp = caze.expected_error

      # Encoding-related errors require byte-level handling that differs between
      # Ruby and Python. These are explicitly skipped rather than failing.
      if exp['message'] == 'invalid start byte'
        skip "Encoding error test '#{caze.name}' is not applicable to this Ruby implementation"
      end

      begin
        NestedText.load(caze.input_string, strict: true)
      rescue ERRORS::ParseError => e
        assert_equal exp['message'], e.message_raw, "#{caze.name}: message is wrong"
        assert_equal exp['lineno'], e.lineno, "#{caze.name}: lineno is wrong"
        assert_equal exp['colno'], e.colno, "#{caze.name}: colno is wrong" if exp.key?('colno')
        assert_equal exp['line'], e.line, "#{caze.name}: line is wrong" if exp.key?('line')
      rescue StandardError => e
        raise "#{caze.name}: unexpected #{e.class}: #{e.message}\nExpected error: #{exp['message']}\n#{e.backtrace.first(5).join("\n")}"
      else
        raise "#{caze.name}: no exception raised, expected: #{exp['message']}"
      end
    end
  end
end
