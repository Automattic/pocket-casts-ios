# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
require 'yaml'

# Finds credentials in what an .xcarchive ships, reporting each by digest so its value never reaches the log.
module SecretScan
  MACH_O_MAGICS = ["\xCF\xFA\xED\xFE", "\xCE\xFA\xED\xFE", "\xCA\xFE\xBA\xBE"].map(&:b).freeze
  PRINTABLE_RUN = /[\x20-\x7e]{8,}/n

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
    MACH_O_MAGICS.include?(File.binread(path, 4).to_s.b)
  end

  # TruffleHog misreads Mach-O files as brotli and drops them, so scan their strings instead.
  # Xcode's `strings` stops before `__LINKEDIT`, hence the in-process regex.
  def dump_strings(binary, destination)
    File.open(destination, 'w') do |file|
      File.binread(binary).scan(PRINTABLE_RUN) { |run| file.puts(run) }
    end
  end

  def load_baseline(path)
    entries = YAML.safe_load_file(path) || []
    entries.each do |entry|
      missing = %w[detector digest reason].select { |key| entry[key].to_s.strip.empty? }
      raise ArgumentError, "Baseline entry #{entry.inspect} is missing #{missing.join(', ')}" unless missing.empty?
    end
    entries.to_set { |entry| [entry['detector'], entry['digest']] }
  end

  def approved?(finding, baseline)
    baseline.include?([finding.detector, finding.digest])
  end

  # Returns the findings under the archive's Products/ tree, the part that ships.
  def scan_archive(archive_zip, detectors:, trufflehog: 'trufflehog')
    Dir.mktmpdir('secret-scan') do |work|
      extracted = File.join(work, 'archive')
      run!('unzip', '-q', archive_zip, '-d', extracted)
      products = Dir.glob(File.join(extracted, '*.xcarchive', 'Products')).first
      raise ArgumentError, "No *.xcarchive/Products in #{archive_zip}" unless products

      scan_tree(products, work, detectors: detectors, trufflehog: trufflehog)
    end
  end

  def scan_tree(root, work, detectors:, trufflehog:)
    dumps_dir = File.join(work, 'strings')
    FileUtils.mkdir_p(dumps_dir)
    sources = {}
    binaries = []

    Dir.glob(File.join(root, '**', '*'), File::FNM_DOTMATCH).sort.each do |path|
      next unless File.file?(path) && !File.symlink?(path) && mach_o?(path)

      dump = File.join(dumps_dir, format('%05d.txt', binaries.size))
      dump_strings(path, dump)
      sources[dump] = path
      binaries << path
    end

    exclude = File.join(work, 'exclude-binaries.txt')
    File.write(exclude, binaries.map { |path| "^#{Regexp.escape(path)}$" }.join("\n"))

    results = run_trufflehog(trufflehog, [root, dumps_dir], detectors: detectors, exclude: exclude)
    results.map do |result|
      file = result.dig('SourceMetadata', 'Data', 'Filesystem', 'file')
      origin = sources.fetch(file, file)
      Finding.new(
        detector: detector_name(result),
        digest: digest(result.fetch('Raw')),
        path: origin.delete_prefix("#{root}/")
      )
    end.uniq
  end

  def detector_name(result)
    result['DetectorName'] == 'CustomRegex' ? result.dig('ExtraData', 'name') : result['DetectorName']
  end

  def run_trufflehog(trufflehog, paths, detectors:, exclude:)
    command = [
      trufflehog, 'filesystem', *paths,
      '--config', detectors,
      '--exclude-paths', exclude,
      '--no-verification', '--no-update', '--json', '--fail-on-scan-errors'
    ]
    stdout, stderr, status = Open3.capture3(*command)
    errors = scan_errors(stderr)
    # A file TruffleHog can't read is logged and skipped, even with --fail-on-scan-errors.
    raise "TruffleHog could not scan everything (exit #{status.exitstatus}):\n#{errors.join("\n")}" unless status.success? && errors.empty?

    stdout.each_line.filter_map do |line|
      parsed = JSON.parse(line)
      parsed if parsed.key?('Raw')
    rescue JSON::ParserError
      nil
    end
  end

  # TruffleHog's logs can quote the matched value, so only surface the error messages.
  def scan_errors(stderr)
    stderr.each_line.filter_map do |line|
      entry = JSON.parse(line)
      "#{entry['msg']}: #{entry['error']}" if entry['level'] == 'error'
    rescue JSON::ParserError
      nil
    end.uniq
  end

  def run!(*command)
    _, stderr, status = Open3.capture3(*command)
    raise "#{command.first} failed: #{stderr}" unless status.success?
  end
end
