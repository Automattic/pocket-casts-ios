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

  def test_in_archive_payload_link_scans_ordinary_resources
    File.symlink('Demo.app', File.join(@dir, 'Payload'))
    write(@app, 'config.json', JSON.generate(zendesk: FAKE_TOKEN))
    archive = File.join(@dir, 'demo.ipa')
    assert system('zip', '-qry', archive, 'Demo.app', 'Payload', chdir: @dir)

    output, status = scan(archive, baseline: @baseline)
    assert_equal 1, status.exitstatus, output
    assert_includes output, "UNAPPROVED  ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  config.json"
  end

  def test_approved_plist_strings_and_opaque_data_each_produce_one_digest
    key = "sk_live_#{Digest::SHA256.hexdigest('synthetic Stripe fixture')[0, 24]}"
    digest = SecretScan.digest(key)
    File.write(@baseline, [{ 'detector' => 'Stripe', 'digest' => digest, 'reason' => 'Fixture.' }].to_yaml)
    script = <<~PYTHON
      import plistlib, sys
      values = [sys.stdin.read(), "more"]
      if sys.argv[1] == "data":
          values = [bytes([255]) + values[0].encode(), b"more"]
      encoded = plistlib.dumps(values, fmt=plistlib.FMT_BINARY)
      if sys.argv[1] == "nested":
          encoded = plistlib.dumps({"embedded": encoded}, fmt=plistlib.FMT_BINARY)
      sys.stdout.buffer.write(encoded)
    PYTHON
    %w[string data nested].each do |kind|
      data, status = Open3.capture2('python3', '-I', '-c', script, kind, stdin_data: key, binmode: true)
      assert_predicate status, :success?
      assert_includes data, key + (kind == 'data' ? 'Dmore' : 'Tmore')
      write(@app, 'Settings.plist', data)

      output, status = scan(@app, baseline: @baseline)
      assert_equal 0, status.exitstatus, output
      assert_includes output, '1 approved finding(s), 0 not in the baseline.'
      assert_includes output, "Stripe  #{digest}  Demo.app/Settings.plist"
      refute_includes output, key
    end
  end

  def test_opaque_data_uses_the_plist_key_as_detector_context
    script = <<~PYTHON
      import plistlib, sys
      value = bytes([255]) + sys.stdin.buffer.read() + bytes([0])
      values = {"first": value, "padding": "x" * 32768, "zendesk": value}
      sys.stdout.buffer.write(plistlib.dumps(values, fmt=plistlib.FMT_BINARY, sort_keys=False))
    PYTHON
    data, status = Open3.capture2('python3', '-I', '-c', script, stdin_data: FAKE_TOKEN, binmode: true)
    assert_predicate status, :success?
    write(@app, 'Settings.plist', data)

    output, status = scan(@app, baseline: @baseline)
    assert_equal 1, status.exitstatus, output
    assert_includes output, "ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  Demo.app/Settings.plist"
  end

  def test_exact_length_utf16_credential_after_an_ascii_c_string
    write(@app, 'demo', "#{MACH_O_HEADER}zendesk\0foo\0#{FAKE_TOKEN.encode('UTF-16LE').b}")
    output, status = scan(@app, baseline: @baseline)

    assert_equal 1, status.exitstatus, output
    assert_includes output, "ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  Demo.app/demo"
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
