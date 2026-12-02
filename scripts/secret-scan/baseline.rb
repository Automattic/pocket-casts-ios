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
    end
    entries.to_set { |entry| [entry['detector'], entry['digest']] }
  end

  def approved?(finding, baseline)
    baseline.include?([finding.detector, finding.digest])
  end
end
