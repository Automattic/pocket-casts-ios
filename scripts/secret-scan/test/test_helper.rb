# frozen_string_literal: true

require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require_relative '../secret_scan'

# Paths and data shared by the secret scan tests.
module SecretScanFixtures
  SCAN = File.expand_path('../scan', __dir__)
  MACH_O_HEADER = "\xCF\xFA\xED\xFE\x0C\x00\x00\x01".b
  # Shaped like a Zendesk API token; not a real one.
  FAKE_TOKEN = 'FakeZendeskTokenForSecretScanTests0000AB'

  def scan(*inputs, baseline:, trufflehog: 'trufflehog', chdir: Dir.pwd)
    Open3.capture2e('ruby', SCAN, '--trufflehog', trufflehog, '--baseline', baseline, *inputs, chdir: chdir)
  end

  def write(dir, name, content)
    path = File.join(dir, name)
    File.binwrite(path, content)
    path
  end

  def stub_trufflehog(dir, command)
    trufflehog = write(dir, 'trufflehog', "#!/bin/sh\n#{command}\nexit 0\n")
    File.chmod(0o755, trufflehog)
    trufflehog
  end

  def fake_app(dir, name)
    app = File.join(dir, name)
    write_binary(File.join(app, File.basename(name, '.app')))
    app
  end

  def fake_archive(dir, binary_path: 'Products/Applications/demo.app/demo')
    root = File.join(dir, 'build')
    write_binary(File.join(root, 'demo.xcarchive', binary_path))
    app = File.join(root, 'demo.xcarchive', 'Products', 'Applications', 'demo.app')
    FileUtils.mkdir_p(app)
    write(app, 'Info.plist', '<plist/>')
    zip(root, 'demo.xcarchive', File.join(dir, 'demo.xcarchive.zip'))
  end

  def fake_ipa(dir)
    root = File.join(dir, 'ipa')
    write_binary(File.join(root, 'Payload', 'demo.app', 'demo'))
    zip(root, 'Payload', File.join(dir, 'demo.ipa'))
  end

  def zip(root, entry, destination)
    _, stderr, status = Open3.capture3('zip', '-qr', destination, entry, chdir: root)
    raise stderr unless status.success?

    destination
  end

  def write_binary(path)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, "#{MACH_O_HEADER}#{"\0" * 64}https://example.zendesk.com/api/v2\0#{FAKE_TOKEN}\0")
  end
end
