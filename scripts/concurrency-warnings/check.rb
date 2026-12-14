#!/usr/bin/env ruby
# frozen_string_literal: true

# Counts the Swift concurrency warnings in xcodebuild logs per target and category,
# and fails if a count is higher than in the baseline file.
#
# Usage: scripts/concurrency-warnings/check.rb [--update] <baseline.json> <xcodebuild.log>...
#
#   --update  Write the counts of the targets built in the logs to the baseline file.
#
# The logs must come from clean builds: an incremental build only prints the warnings of the files it recompiles.
# Targets that the logs don't build are skipped, and `--update` keeps their counts.

require 'json'

TARGET_PATTERN = /\(in target '(?<target>[^']+)' from project '[^']+'\)$/
WARNING_PATTERN = %r{^(?<location>/.+?:\d+:\d+): warning: (?<message>.+)$}
GROUP_PATTERN = / \[#(?<group>\w+)\]$/
CONCURRENCY_PATTERN = /Sendable|isolated|isolation|global actor|@preconcurrency|data race/

# Categories for the concurrency warnings that the compiler doesn't put in a diagnostic group
UNGROUPED_CATEGORIES = {
  "does not conform to the 'Sendable' protocol" => 'SendableConformance',
  'cannot be sent' => 'NonSendableEnteringActor',
  'can not be referenced from a nonisolated' => 'ActorIsolatedReference'
}.freeze

# Returns the category of a concurrency warning, or nil for other warnings.
def category(message)
  return nil unless message.match?(CONCURRENCY_PATTERN)

  message[GROUP_PATTERN, :group] || UNGROUPED_CATEGORIES.find { |text, _| message.include?(text) }&.last || 'Other'
end

# Returns the unique concurrency warnings per target as `{ target => { category => [warning] } }`,
# and the names of all targets the logs built.
def parse(log_paths)
  warnings = Hash.new { |hash, target| hash[target] = Hash.new { |inner, name| inner[name] = Set.new } }
  built_targets = Set.new
  log_paths.each do |path|
    target = nil
    File.foreach(path, encoding: 'UTF-8', invalid: :replace) do |line|
      line = line.chomp
      if (match = line.match(TARGET_PATTERN))
        target = match[:target]
        built_targets << target
      elsif target && (match = line.match(WARNING_PATTERN)) && (name = category(match[:message]))
        warnings[target][name] << line
      end
    end
  end
  [warnings, built_targets]
end

def counts(warnings)
  warnings.sort.to_h do |target, categories|
    [target, categories.sort.to_h { |name, lines| [name, lines.size] }]
  end
end

update = ARGV.delete('--update')
abort File.read(__FILE__)[/^# Usage.*?\n#\n(?:#.*\n)*/].gsub(/^# ?/, '') if ARGV.size < 2 || ARGV.any? { |arg| arg.start_with?('-') }
baseline_path, *log_paths = ARGV
missing = log_paths.reject { |path| File.file?(path) }
abort "Log not found: #{missing.join(', ')}" unless missing.empty?
abort "Baseline not found: #{baseline_path}" unless update || File.file?(baseline_path)

warnings, built_targets = parse(log_paths)
found = counts(warnings)
baseline = File.exist?(baseline_path) ? JSON.parse(File.read(baseline_path)) : {}

if update
  File.write(baseline_path, "#{JSON.pretty_generate(baseline.except(*built_targets).merge(found).sort.to_h)}\n")
  puts "Updated #{baseline_path}"
  exit
end

increases = []
decreases = []
(baseline.keys | found.keys).sort.each do |target|
  unless built_targets.include?(target)
    puts "#{target}: not built in these logs, skipped"
    next
  end
  expected = baseline.fetch(target, {})
  actual = found.fetch(target, {})
  (expected.keys | actual.keys).sort.each do |name|
    was = expected.fetch(name, 0)
    now = actual.fetch(name, 0)
    puts "#{target}: #{name} #{now} (baseline #{was})"
    increases << [target, name, was, now] if now > was
    decreases << [target, name, was, now] if now < was
  end
end

unless decreases.empty?
  puts "\nFewer concurrency warnings than in #{baseline_path}. Lower the baseline with:"
  puts "  scripts/concurrency-warnings/check.rb --update #{baseline_path} <xcodebuild.log>"
  decreases.each { |target, name, was, now| puts "  #{target}: #{name} went down from #{was} to #{now}" }
end

exit if increases.empty?

puts "\nConcurrency warnings went up. Fix the new warnings rather than raising #{baseline_path}."
increases.each do |target, name, was, now|
  puts "\n#{target}: #{name} went up from #{was} to #{now}. The #{name} warnings in #{target}:"
  warnings[target][name].sort.each { |line| puts "  #{line}" }
end
exit 1
