# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
require_relative 'baseline'

# Finds credentials in what an .xcarchive, an .ipa or a built .app ships, reporting each by digest so its value never reaches the log.
module SecretScan
  MACH_O_MAGICS = ["\xCF\xFA\xED\xFE", "\xCE\xFA\xED\xFE", "\xCA\xFE\xBA\xBE"].map(&:b).freeze
  PRINTABLE_RUN = /[\x20-\x7e]{8,}/n
  DETECTORS = File.join(__dir__, 'detectors.yml')

  Finding = Struct.new(:detector, :digest, :path, keyword_init: true) do
    def to_s
      "#{detector}  #{digest}  #{path}"
    end
  end

  module_function

  def digest(value)
    Digest::SHA256.hexdigest(value)[0, 16]
  end

  def mach_o?(path)
    MACH_O_MAGICS.include?(File.binread(path, 4))
  end

  # TruffleHog (seen on 3.99.7) misreads Mach-O files as brotli and drops them, so scan their strings instead.
  # Xcode's `strings` stops before `__LINKEDIT`, hence the in-process regex.
  def dump_strings(binary, destination)
    File.open(destination, 'w') do |file|
      File.binread(binary).scan(PRINTABLE_RUN) { |run| file.puts(run) }
    end
  end

  # Returns the findings in the part of an .xcarchive.zip or .ipa that ships: Products/ or Payload/.
  def scan_archive(archive_zip, trufflehog:)
    Dir.mktmpdir('secret-scan') do |work|
      extracted = File.join(work, 'archive')
      _, stderr, status = Open3.capture3('unzip', '-q', archive_zip, '-d', extracted)
      raise "unzip failed: #{stderr}" unless status.success?

      roots = Dir.glob(['*.xcarchive/Products', 'Payload'], base: extracted)
      raise ArgumentError, "Expected one *.xcarchive/Products or Payload in #{archive_zip}, found #{roots.size}" unless roots.one?

      scan_tree(File.join(extracted, roots.first), work, trufflehog: trufflehog)
    end
  end

  # Returns the findings in a built .app, with paths starting at the bundle, e.g. `podcasts.app/podcasts.debug.dylib`.
  def scan_app(app, trufflehog:)
    # TruffleHog cleans the paths it walks, so a leading `./` would stop the binary exclusions matching.
    app = File.expand_path(app)
    Dir.mktmpdir('secret-scan') do |work|
      scan_tree(app, work, trufflehog: trufflehog).each do |finding|
        finding.path = File.join(File.basename(app), finding.path)
      end
    end
  end

  def shipped_files(root)
    files = Dir.glob('**/*', File::FNM_DOTMATCH, base: root).map { |name| File.join(root, name) }
    files.select! { |path| File.file?(path) && !File.symlink?(path) }
    raise ArgumentError, "No files to scan in #{root}" if files.empty?

    files
  end

  def scan_tree(root, work, trufflehog:)
    dumps_dir = File.join(work, 'strings')
    FileUtils.mkdir_p(dumps_dir)
    sources = {}

    shipped_files(root).each do |path|
      next unless mach_o?(path)

      dump = File.join(dumps_dir, format('%05d.txt', sources.size))
      dump_strings(path, dump)
      sources[dump] = path
    end

    exclude = File.join(work, 'exclude-binaries.txt')
    File.write(exclude, sources.values.map { |path| "^#{Regexp.escape(path)}$" }.join("\n"))

    results = run_trufflehog(trufflehog, [root, dumps_dir], exclude: exclude)
    results.map do |result|
      file = result.dig('SourceMetadata', 'Data', 'Filesystem', 'file')
      origin = sources.fetch(file, file)
      Finding.new(
        detector: detector_name(result),
        digest: digest(secret(result)),
        path: origin.delete_prefix("#{root}/")
      )
    end.uniq
  end

  # `Raw` holds only one part of a multi-part credential, such as an OAuth client ID without its secret.
  def secret(result)
    raw_v2 = result['RawV2']
    raw_v2.is_a?(String) && !raw_v2.empty? ? raw_v2 : result.fetch('Raw')
  end

  def detector_name(result)
    result['DetectorName'] == 'CustomRegex' ? result.dig('ExtraData', 'name') : result['DetectorName']
  end

  def run_trufflehog(trufflehog, paths, exclude:)
    command = [
      trufflehog, 'filesystem', *paths,
      '--config', DETECTORS,
      '--exclude-paths', exclude,
      '--no-verification', '--no-update', '--json', '--fail-on-scan-errors'
    ]
    stdout, stderr, status = Open3.capture3(*command)
    # A file TruffleHog can't read is logged and skipped, even with --fail-on-scan-errors.
    raise "TruffleHog could not scan everything (exit #{status.exitstatus})" if !status.success? || scan_error_logged?(stderr)

    stdout.each_line.map do |line|
      parsed = JSON.parse(line)
      raise JSON::ParserError unless parsed.is_a?(Hash) && parsed['Raw'].is_a?(String)

      parsed
    rescue JSON::ParserError
      raise 'TruffleHog printed a line that is not a JSON result; its output format may have changed'
    end
  end

  # TruffleHog diagnostics can contain input data, including in the message and error fields.
  def scan_error_logged?(stderr)
    stderr.each_line.any? do |line|
      entry = JSON.parse(line)
      entry.is_a?(Hash) && entry['level'] == 'error'
    rescue JSON::ParserError
      false
    end
  end
end
