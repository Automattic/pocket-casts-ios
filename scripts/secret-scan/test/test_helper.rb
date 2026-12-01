# frozen_string_literal: true

require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require_relative '../secret_scan'

# Paths and data shared by the secret scan tests.
module SecretScanFixtures
  SCAN = File.expand_path('../scan-archive', __dir__)
  MACH_O_HEADER = "\xCF\xFA\xED\xFE\x0C\x00\x00\x01".b
  # Shaped like a Zendesk API token; not a real one.
  FAKE_TOKEN = 'FakeZendeskTokenForSecretScanTests0000AB'

  def write(dir, name, content)
    path = File.join(dir, name)
    File.binwrite(path, content)
    path
  end
end
