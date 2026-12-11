# frozen_string_literal: true

require 'yaml'

# The findings approved to ship, in `baseline.yml`.
module SecretScan
  module_function

  def load_baseline(path)
    entries = YAML.safe_load_file(path)
    entries = [] if entries.nil?
    raise ArgumentError, "Expected a list of baseline entries in #{path}" unless entries.is_a?(Array)

    entries.each_with_index.to_set do |entry, index|
      baseline_key(entry, "Baseline entry #{index + 1} in #{path}")
    end
  rescue Psych::Exception
    raise ArgumentError, "Invalid YAML in baseline #{path}"
  end

  def baseline_key(entry, location)
    raise ArgumentError, "#{location} must be a mapping" unless entry.is_a?(Hash)

    missing = %w[detector digest reason].select { |key| entry[key].to_s.strip.empty? }
    raise ArgumentError, "#{location} is missing #{missing.join(', ')}" unless missing.empty?

    digest = entry['digest']
    return [entry['detector'], digest] if digest.is_a?(String) && digest.match?(/\A\h{16}\z/)

    raise ArgumentError, "#{location}: digest must be 16 hex characters, quoted if all digits"
  end

  def approved?(finding, baseline)
    baseline.include?([finding.detector, finding.digest])
  end
end
