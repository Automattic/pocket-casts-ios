# frozen_string_literal: true

require_relative 'test_helper'

# Runs `scan-archive` end to end on synthetic archives.
class ScanArchiveTest < Minitest::Test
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

  def test_token_in_built_app_fails_the_scan
    skip_without_trufflehog
    Dir.mktmpdir do |dir|
      output, status = scan(fake_app(dir, 'demo.app'), baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 1, status.exitstatus, output
      assert_includes output, "UNAPPROVED  ZendeskShapedToken  #{SecretScan.digest(FAKE_TOKEN)}  demo.app/demo"
      refute_includes output, FAKE_TOKEN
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
      trufflehog = write(dir, 'trufflehog', <<~SH)
        #!/bin/sh
        echo '{"level":"error","msg":"error reading chunk","error":"brotli: CL_SPACE"}' >&2
        exit 0
      SH
      File.chmod(0o755, trufflehog)

      output, status = scan(fake_archive(dir), baseline: write(dir, 'baseline.yml', '[]'), trufflehog: trufflehog)

      assert_equal 2, status.exitstatus, output
      assert_includes output, 'error reading chunk: brotli: CL_SPACE'
    end
  end

  def test_unreadable_archive_exits_with_two
    Dir.mktmpdir do |dir|
      output, status = scan(write(dir, 'broken.xcarchive.zip', 'not a zip'), baseline: write(dir, 'baseline.yml', '[]'))

      assert_equal 2, status.exitstatus, output
    end
  end

  private

  def fake_app(dir, name)
    app = File.join(dir, name)
    write_binary(File.join(app, File.basename(name, '.app')))
    app
  end

  def fake_archive(dir, binary_path: 'Products/Applications/demo.app/demo')
    root = File.join(dir, 'build')
    write_binary(File.join(root, 'demo.xcarchive', binary_path))
    FileUtils.mkdir_p(File.join(root, 'demo.xcarchive', 'Products'))
    archive = File.join(dir, 'demo.xcarchive.zip')
    _, stderr, status = Open3.capture3('zip', '-qr', archive, 'demo.xcarchive', chdir: root)
    raise stderr unless status.success?

    archive
  end

  def write_binary(path)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, "#{MACH_O_HEADER}#{"\0" * 64}https://example.zendesk.com/api/v2\0#{FAKE_TOKEN}\0")
  end

  def scan(*inputs, baseline:, trufflehog: 'trufflehog')
    Open3.capture2e('ruby', SCAN, '--trufflehog', trufflehog, '--baseline', baseline, *inputs)
  end

  def skip_without_trufflehog
    skip 'trufflehog is not installed' unless system('command -v trufflehog > /dev/null')
  end
end
