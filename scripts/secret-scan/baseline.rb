# frozen_string_literal: true

require 'yaml'

# The findings approved to ship, in `baseline.yml`.
module SecretScan
  module_function

  def load_baseline(path)
    entries = YAML.safe_load_file(path) || []
    entries.each do |entry|
      missing = %w[detector digest reason].select { |key| entry[key].to_s.strip.empty? }
      raise ArgumentError, "Baseline entry #{entry.inspect} is missing #{missing.join(', ')}" unless missing.empty?
      next if entry['digest'].is_a?(String) && entry['digest'].match?(/\A\h{16}\z/)

      raise ArgumentError, "Baseline entry #{entry.inspect} in #{path}: digest must be 16 hex characters, quoted if all digits"
    end
    entries.to_set { |entry| [entry['detector'], entry['digest']] }
  end

  def approved?(finding, baseline)
    baseline.include?([finding.detector, finding.digest])
  end
end
