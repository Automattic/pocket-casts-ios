# frozen_string_literal: true

require 'json'
require 'open3'

# Prepare text for the detectors from shipped Apple binary formats.
module SecretScan
  MACH_O_MAGICS = ["\xCF\xFA\xED\xFE", "\xCE\xFA\xED\xFE", "\xCA\xFE\xBA\xBE"].map(&:b).freeze
  # ASCII credential text can also appear as alternating printable and NUL bytes in UTF-16.
  # Keep both forms in file order so detector keywords stay near their values.
  PRINTABLE_RUN = /[\x20-\x7e]{4,}|[\x20-\x7e](?:\x00[\x20-\x7e]){3,}/n

  module_function

  def binary_format(path)
    header = File.binread(path, 8).to_s
    return :mach_o if MACH_O_MAGICS.include?(header.byteslice(0, 4))

    :binary_plist if header == 'bplist00'
  end

  # TruffleHog (seen on 3.99.7) misreads Mach-O files as brotli and drops them, so scan their strings instead.
  # Xcode's `strings` stops before `__LINKEDIT`, hence the in-process regex.
  def dump_strings(binary, destination)
    bytes = File.binread(binary)
    File.open(destination, 'w') do |file|
      offset = 0
      while (run = PRINTABLE_RUN.match(bytes, offset))
        text = run[0]
        file.puts(text.delete("\0"))
        # A UTF-16 run can share its last printable byte with the start of an ASCII string.
        offset = run.end(0)
        offset -= 1 if text.include?("\0")
      end
    end
  end

  def shipped_files(root)
    files = Dir.glob('**/*', File::FNM_DOTMATCH, base: root).map { |name| File.join(root, name) }
    files.select! { |path| File.file?(path) && !File.symlink?(path) }
    raise ArgumentError, "No files to scan in #{root}" if files.empty?

    files
  end

  # Keep the original plists in the raw scan too, since they may contain binary data.
  def prepare_dumps(root, dumps_dir)
    binaries = {}
    plists = {}
    shipped_files(root).each_with_index do |path, index|
      dump = File.join(dumps_dir, "#{index}.txt")
      case binary_format(path)
      when :mach_o
        dump_strings(path, dump)
        binaries[dump] = path
      when :binary_plist
        plists[dump] = path
      end
    end
    unless plists.empty?
      helper = File.join(__dir__, 'dump_binary_plists.py')
      failed_dump, _, status = Open3.capture3('python3', '-I', helper, stdin_data: JSON.generate(plists))
      raise "Could not decode binary plist: #{plists.fetch(failed_dump.chomp, root)}" unless status.success?
    end
    [binaries.merge(plists), binaries.values]
  end
end
