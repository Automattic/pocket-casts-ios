# frozen_string_literal: true

require_relative 'test_helper'

# Runs `scan` on inputs and TruffleHog output that must fail the scan rather than pass as clean.
class ScanFailureTest < Minitest::Test
  include SecretScanFixtures

  def test_files_trufflehog_could_not_read_fail_the_scan
    Dir.mktmpdir do |dir|
      trufflehog = stub_trufflehog(dir, %q(echo '{"level":"error","msg":"error reading chunk","error":"private test data"}' >&2))

      output, status = scan(fake_archive(dir), baseline: write(dir, 'baseline.yml', '[]'), trufflehog: trufflehog)

      assert_equal 2, status.exitstatus, output
      assert_includes output, 'TruffleHog could not scan everything'
      refute_includes output, 'private test data'
    end
  end

  def test_invalid_baseline_does_not_log_entry_contents
    Dir.mktmpdir do |dir|
      baseline = write(dir, 'baseline.yml', "- detector: X\n  digest: private-test-data\n  reason: Fixture.\n")
      output, status = scan(fake_app(dir, 'demo.app'), baseline: baseline)

      assert_equal 2, status.exitstatus, output
      assert_includes output, "Baseline entry 1 in #{baseline}"
      refute_includes output, 'private-test-data'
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

  def test_archive_root_must_resolve_to_a_directory_within_the_extracted_archive
    Dir.mktmpdir do |dir|
      extracted = File.join(dir, 'archive')
      sibling = File.join(dir, 'archive-sibling')
      Dir.mkdir(extracted)
      Dir.mkdir(sibling)
      payload = File.join(extracted, 'Payload')
      [sibling, extracted, write(extracted, 'resource', 'fixture')].each do |target|
        File.symlink(target, payload)
        error = assert_raises(ArgumentError) { SecretScan.archive_root(extracted, 'demo.ipa') }
        assert_match(/shipped directory inside/, error.message)
        File.unlink(payload)
      end
    end
  end

  def test_empty_app_fails_the_scan
    Dir.mktmpdir do |dir|
      app = File.join(dir, 'demo.app')
      Dir.mkdir(app)
      output, status = scan(app, baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 2, status.exitstatus, output
      assert_includes output, 'No files to scan'
    end
  end
end
