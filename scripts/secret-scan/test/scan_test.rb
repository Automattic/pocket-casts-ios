# frozen_string_literal: true

require_relative 'test_helper'

# Runs `scan` end to end on synthetic archives and apps.
class ScanTest < Minitest::Test
  include SecretScanFixtures

  def test_token_in_shipped_binary_fails_the_scan
    skip_without_trufflehog
    Dir.mktmpdir do |dir|
      output, status = scan(fake_archive(dir), baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 1, status.exitstatus, output
      assert_includes output, "UNAPPROVED  ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  Applications/demo.app/demo"
      refute_includes output, FAKE_TOKEN
    end
  end

  def test_token_in_baseline_passes_the_scan
    skip_without_trufflehog
    Dir.mktmpdir do |dir|
      baseline = write(dir, 'baseline.yml', <<~YAML)
        - detector: ZendeskShapedToken
          digest: #{SecretScan.digest(FAKE_TOKEN)}
          reason: Test fixture.
      YAML

      output, status = scan(fake_archive(dir), baseline: baseline)

      assert_equal 0, status.exitstatus, output
      assert_includes output, '1 approved finding(s), 0 not in the baseline.'
    end
  end

  def test_token_outside_products_is_ignored
    skip_without_trufflehog
    Dir.mktmpdir do |dir|
      archive = fake_archive(dir, binary_path: 'dSYMs/demo.app.dSYM/Contents/Resources/DWARF/demo')

      output, status = scan(archive, baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 0, status.exitstatus, output
    end
  end

  def test_token_in_ipa_fails_the_scan
    skip_without_trufflehog
    Dir.mktmpdir do |dir|
      output, status = scan(fake_ipa(dir), baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 1, status.exitstatus, output
      assert_includes output, "UNAPPROVED  ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  demo.app/demo"
    end
  end

  def test_token_in_built_app_fails_the_scan
    skip_without_trufflehog
    Dir.mktmpdir do |dir|
      output, status = scan(fake_app(dir, 'demo.app'), baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 1, status.exitstatus, output
      assert_includes output, "UNAPPROVED  ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  demo.app/demo"
      refute_includes output, FAKE_TOKEN
    end
  end

  def test_app_path_spelling_does_not_change_the_findings
    skip_without_trufflehog
    Dir.mktmpdir do |dir|
      fake_app(dir, 'demo.app')
      baseline = write(dir, 'baseline.yml', '[]')

      ['./demo.app', 'demo.app/'].each do |input|
        output, status = scan(input, baseline: baseline, chdir: dir)

        assert_equal 1, status.exitstatus, output
        assert_includes output, '1 not in the baseline'
        assert_match(%r{  demo\.app/demo$}, output)
      end
    end
  end

  def test_every_input_is_scanned
    skip_without_trufflehog
    Dir.mktmpdir do |dir|
      clean = File.join(dir, 'clean.app')
      FileUtils.mkdir_p(clean)

      output, status = scan(clean, fake_app(dir, 'clip.app'), baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 1, status.exitstatus, output
      assert_includes output, 'clip.app/clip'
    end
  end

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

  private

  def scan(*inputs, baseline:, trufflehog: 'trufflehog', chdir: Dir.pwd)
    Open3.capture2e('ruby', SCAN, '--trufflehog', trufflehog, '--baseline', baseline, *inputs, chdir: chdir)
  end

  def skip_without_trufflehog
    skip 'trufflehog is not installed' unless system('command -v trufflehog > /dev/null')
  end
end
