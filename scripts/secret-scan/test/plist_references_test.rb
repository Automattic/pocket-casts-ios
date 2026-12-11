# frozen_string_literal: true

require_relative 'test_helper'

# Binary plist graph fixtures and data that only the raw scanner can decode.
class PlistReferencesTest < Minitest::Test
  include SecretScanFixtures

  def setup
    @dir = Dir.mktmpdir
    @app = File.join(@dir, 'Demo.app')
    Dir.mkdir(@app)
    @baseline = write(@dir, 'baseline.yml', '[]')
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def test_shared_array_and_dictionary_retain_the_second_keys_context_and_terminate_cycles
    skip 'trufflehog is not installed' unless system('command -v trufflehog > /dev/null')
    write_plist('shared', FAKE_TOKEN)
    output, status = scan(@app, baseline: @baseline)

    assert_equal 1, status.exitstatus, output
    assert_includes output, "ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  Demo.app/Shared.plist"
    refute_includes output, FAKE_TOKEN
  end

  def test_excessive_expansion_reports_an_incomplete_scan
    write_plist('budget')
    output, status = scan(@app, baseline: @baseline, trufflehog: stub_trufflehog(@dir, 'exit 0'))

    assert_equal 2, status.exitstatus, output
    assert_includes output, 'Binary plist expansion limit exceeded'
    assert_includes output, 'Shared.plist'
    refute_includes output, 'sample metadata'
  end

  def test_raw_scan_finds_an_approved_credential_in_gzip_data
    skip 'trufflehog is not installed' unless system('command -v trufflehog > /dev/null')
    key = "sk_live_#{Digest::SHA256.hexdigest('synthetic compressed Stripe fixture')[0, 24]}"
    digest = SecretScan.digest(key)
    write_plist('gzip', key)
    dumps = File.join(@dir, 'dumps')
    Dir.mkdir(dumps)
    sources = SecretScan.prepare_dumps(@app, dumps)
    refute_includes File.read(sources.keys.find { |path| File.basename(path) == 'strings.txt' }), 'sk_live_'
    File.write(@baseline, [{ 'detector' => 'Stripe', 'digest' => digest, 'reason' => 'Fixture.' }].to_yaml)

    output, status = scan(@app, baseline: @baseline)
    assert_equal 0, status.exitstatus, output
    assert_includes output, '1 approved finding(s), 0 not in the baseline.'
    assert_includes output, "Stripe  #{digest}  Demo.app/Shared.plist"
    refute_includes output, key
  end

  private

  def write_plist(kind, value = '')
    path = File.join(@app, 'Shared.plist')
    _, status = Open3.capture2('python3', '-I', File.join(__dir__, 'plist_fixture.py'), kind, path, stdin_data: value)
    assert_predicate status, :success?
  end
end
