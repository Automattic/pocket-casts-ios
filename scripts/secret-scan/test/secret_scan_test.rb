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

      assert_equal :mach_o, SecretScan.binary_format(binary)
      assert_nil SecretScan.binary_format(plist)
      assert_nil SecretScan.binary_format(write(dir, 'empty', ''))
    end
  end

  def test_strings_dump_keeps_three_character_keywords
    Dir.mktmpdir do |dir|
      binary = write(dir, 'app', "#{MACH_O_HEADER}ab\0box\0mux\0zendesk\0\x01\x02#{FAKE_TOKEN}\0")
      dump = File.join(dir, 'dump.txt')

      SecretScan.dump_strings(binary, dump)

      assert_equal ['box', 'mux', 'zendesk', FAKE_TOKEN], File.readlines(dump, chomp: true)
    end
  end

  def test_ascii_string_next_to_utf16_text_is_kept_intact
    Dir.mktmpdir do |dir|
      binary = write(dir, 'demo', "#{MACH_O_HEADER}a\0b\0c\0Plaintext")
      dump = File.join(dir, 'strings')
      SecretScan.dump_strings(binary, dump)

      assert_includes File.readlines(dump, chomp: true), 'Plaintext'
    end
  end

  def test_utf16_word_after_printable_non_latin_bytes_is_kept_intact
    Dir.mktmpdir do |dir|
      %w[UTF-16LE UTF-16BE].each do |encoding|
        binary = write(dir, 'app', MACH_O_HEADER + '你好ReleaseChannel'.encode(encoding).b)
        dump = File.join(dir, 'strings')
        SecretScan.dump_strings(binary, dump)

        assert_includes File.readlines(dump, chomp: true), 'ReleaseChannel'
      end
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
