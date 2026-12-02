# frozen_string_literal: true

require_relative 'test_helper'

# Runs `scan` on inputs and TruffleHog output that must fail the scan rather than pass as clean.
class ScanFailureTest < Minitest::Test
  include SecretScanFixtures

  def test_files_trufflehog_could_not_read_fail_the_scan
    Dir.mktmpdir do |dir|
      trufflehog = stub_trufflehog(dir, %q(echo '{"level":"error","msg":"error reading chunk","error":"brotli: CL_SPACE"}' >&2))

      output, status = scan(fake_archive(dir), baseline: write(dir, 'baseline.yml', '[]'), trufflehog: trufflehog)

      assert_equal 2, status.exitstatus, output
      assert_includes output, 'error reading chunk: brotli: CL_SPACE'
    end
  end

  def test_output_that_is_not_a_json_result_fails_the_scan
    Dir.mktmpdir do |dir|
      trufflehog = stub_trufflehog(dir, "echo 'Found unverified result'")

      output, status = scan(fake_archive(dir), baseline: write(dir, 'baseline.yml', '[]'), trufflehog: trufflehog)

      assert_equal 2, status.exitstatus, output
      assert_includes output, 'not a JSON result'
    end
  end

  def test_json_without_a_raw_value_fails_the_scan
    ['{"level":"error","msg":"boom"}', '{"Raw":null}', '[]'].each do |json|
      Dir.mktmpdir do |dir|
        trufflehog = stub_trufflehog(dir, "echo '#{json}'")

        output, status = scan(fake_archive(dir), baseline: write(dir, 'baseline.yml', '[]'), trufflehog: trufflehog)

        assert_equal 2, status.exitstatus, output
        assert_includes output, 'not a JSON result'
      end
    end
  end

  def test_unreadable_archive_exits_with_two
    Dir.mktmpdir do |dir|
      output, status = scan(write(dir, 'broken.xcarchive.zip', 'not a zip'), baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 2, status.exitstatus, output
    end
  end
end
