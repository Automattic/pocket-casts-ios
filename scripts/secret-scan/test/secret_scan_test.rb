# frozen_string_literal: true

require_relative 'test_helper'

# Tests the scanner's building blocks without TruffleHog.
class SecretScanTest < Minitest::Test
  include SecretScanFixtures

  def test_digest_is_a_sha256_prefix
    assert_equal '2cf24dba5fb0a30e', SecretScan.digest('hello')
  end

  def test_secrets_sharing_an_id_get_different_digests
    first = { 'Raw' => 'client-id', 'RawV2' => 'client-id:secret-one' }
    second = { 'Raw' => 'client-id', 'RawV2' => 'client-id:secret-two' }

    refute_equal SecretScan.digest(SecretScan.secret(first)), SecretScan.digest(SecretScan.secret(second))
  end

  def test_single_part_secret_is_fingerprinted_by_raw
    assert_equal 'AIzaKey', SecretScan.secret({ 'Raw' => 'AIzaKey', 'RawV2' => '' })
    assert_equal 'AIzaKey', SecretScan.secret({ 'Raw' => 'AIzaKey' })
  end

  def test_mach_o_files_are_recognised_by_magic
    Dir.mktmpdir do |dir|
      binary = write(dir, 'app', "#{MACH_O_HEADER}rest")
      plist = write(dir, 'Info.plist', '<?xml version="1.0"?>')

      assert SecretScan.mach_o?(binary)
      refute SecretScan.mach_o?(plist)
    end
  end

  def test_strings_dump_keeps_printable_runs_of_eight_or_more
    Dir.mktmpdir do |dir|
      binary = write(dir, 'app', "#{MACH_O_HEADER}short\0https://example.zendesk.com\0\x01\x02#{FAKE_TOKEN}\0")
      dump = File.join(dir, 'dump.txt')

      SecretScan.dump_strings(binary, dump)

      assert_equal ['https://example.zendesk.com', FAKE_TOKEN], File.readlines(dump, chomp: true)
    end
  end

  def test_baseline_entries_need_a_reason
    Dir.mktmpdir do |dir|
      baseline = write(dir, 'baseline.yml', "- detector: X\n  digest: abc\n")

      error = assert_raises(ArgumentError) { SecretScan.load_baseline(baseline) }
      assert_match(/missing reason/, error.message)
    end
  end

  def test_baseline_digests_must_be_hex_strings
    Dir.mktmpdir do |dir|
      baseline = write(dir, 'baseline.yml', "- detector: X\n  digest: 1234567890123456\n  reason: Parses as an Integer.\n")

      error = assert_raises(ArgumentError) { SecretScan.load_baseline(baseline) }
      assert_match(/must be 16 hex characters/, error.message)
    end
  end

  def test_quoted_all_digit_digest_loads
    Dir.mktmpdir do |dir|
      baseline = write(dir, 'baseline.yml', "- detector: X\n  digest: '1234567890123456'\n  reason: Quoted.\n")

      assert_equal Set[%w[X 1234567890123456]], SecretScan.load_baseline(baseline)
    end
  end

  def test_finding_is_approved_only_on_matching_detector_and_digest
    baseline = Set[%w[ZendeskShapedToken abc]]

    assert SecretScan.approved?(finding('ZendeskShapedToken', 'abc'), baseline)
    refute SecretScan.approved?(finding('ZendeskShapedToken', 'def'), baseline)
    refute SecretScan.approved?(finding('Other', 'abc'), baseline)
  end

  private

  def finding(detector, digest)
    SecretScan::Finding.new(detector: detector, digest: digest, path: 'x')
  end
end
