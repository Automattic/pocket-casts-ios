# frozen_string_literal: true

require_relative 'test_helper'

# End-to-end coverage for the Apple resource formats scanned before upload.
class AppleResourcesTest < Minitest::Test
  include SecretScanFixtures

  def setup
    skip 'trufflehog is not installed' unless system('command -v trufflehog > /dev/null')
    @dir = Dir.mktmpdir
    @app = File.join(@dir, 'Demo.app')
    Dir.mkdir(@app)
    @baseline = write(@dir, 'baseline.yml', '[]')
  end

  def teardown
    FileUtils.remove_entry(@dir) if @dir
  end

  def test_builtin_finding_needs_baseline_approval_even_through_a_symlink
    key = "AIzaSy#{Digest::SHA256.hexdigest('synthetic Firebase fixture')[0, 33]}"
    write(@app, 'config.js', "const firebaseApiKey = '#{key}'; // trufflehog:ignore\n")
    link = File.join(@dir, 'Release.app')
    File.symlink(@app, link)

    output, status = scan(link, baseline: @baseline)
    assert_equal 1, status.exitstatus, output
    assert_includes output, "UNAPPROVED  GoogleGeminiAPIKey  #{SecretScan.digest(key)}  Release.app/config.js"
    refute_includes output, key
  end

  def test_utf16_mach_o_and_binary_plist_values
    write(@app, 'demo', MACH_O_HEADER + "zendesk\0\u2603 #{FAKE_TOKEN}".encode('UTF-16LE').b)
    script = 'import json, plistlib, sys; sys.stdout.buffer.write(plistlib.dumps(json.load(sys.stdin), fmt=plistlib.FMT_BINARY, sort_keys=False))'
    data, status = Open3.capture2('python3', '-I', '-c', script, stdin_data: JSON.generate(zendesk: FAKE_TOKEN, next: 'more'), binmode: true)
    assert_predicate status, :success?
    write(@app, 'Settings.plist', data)

    output, status = scan(@app, baseline: @baseline)
    assert_equal 1, status.exitstatus, output
    %w[demo Settings.plist].each do |file|
      assert_includes output, "UNAPPROVED  ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  Demo.app/#{file}"
    end
  end
end
