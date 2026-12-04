# frozen_string_literal: true

module Danger
  # Plugin to flag lines added in a PR that look like secrets (API keys, tokens, private keys).
  #
  # Apps sometimes need to ship a key, so a match is not necessarily a mistake. The check fails until the author
  # explains in a PR comment why the key is needed and how it is scoped, then adds the override label, which turns
  # the failure into a warning.
  #
  # @example Running the check with the default patterns:
  #          secrets_checker.check_added_secrets(override_label: 'secrets reviewed')
  #
  # @example Adding an app-specific pattern and skipping test fixtures:
  #          secrets_checker.check_added_secrets(
  #            override_label: 'secrets reviewed',
  #            additional_patterns: { 'Zendesk app ID' => /\bzd_app_[a-f0-9]{32}\b/ },
  #            ignored_files: ['**/fixtures/**']
  #          )
  #
  # @see Automattic/dangermattic
  # @tags github, pull request, security, secrets
  #
  class SecretsChecker < Plugin
    WELL_KNOWN_PATTERNS = {
      'AWS access key ID' => /\b(?:AKIA|ASIA)[0-9A-Z]{16}\b/,
      'GitHub token' => /\b(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,})\b/,
      'Slack token' => /\bxox[abposr]-[A-Za-z0-9-]{10,}/,
      'Stripe live key' => /\b[rs]k_live_[A-Za-z0-9]{20,}\b/,
      'Google API key' => /\bAIza[0-9A-Za-z_-]{35}(?![0-9A-Za-z_-])/,
      'Private key' => /-----BEGIN (?:[A-Z]+ )*PRIVATE KEY( BLOCK)?-----/,
      'OpenAI or Anthropic API key' => /\bsk-(?:proj-|ant-)?[A-Za-z0-9_-]{32,}/,
      'Buildkite API token' => /\bbkua_[a-f0-9]{40}\b/,
      'Sentry auth token' => %r{\bsntry[su]_[A-Za-z0-9+/=_]{40,}},
      'npm token' => /\bnpm_[A-Za-z0-9]{36}\b/,
      'Linear API key' => /\blin_api_[A-Za-z0-9]{40}\b/
    }.freeze

    GENERIC_SECRET_KIND = 'Secret-like value assigned to a secret-like name'

    GENERIC_ASSIGNMENT = /
      (?<name>[A-Za-z0-9_.-]*(?:secret|token|api[_-]?key|apikey|passw(?:or)?d|private[_-]?key|auth[_-]?key|access[_-]?key|credential)[A-Za-z0-9_.-]*)
      ["']?\s*(?:=|:=|=>|:)\s*@?
      (?<quote>["'])(?<value>[^"'\s]{20,})\k<quote>
    /ix

    PLACEHOLDER_HINTS = /example|placeholder|your[_-]|changeme|dummy|fake|redacted|xxxx|\*\*\*\*|\$\{|\$\(|\{\{|</i
    DIGEST_NAME = /sha\d*|hash|checksum|digest|fingerprint/i
    TOKEN_CHARACTERS = %r{\A[A-Za-z0-9+/=_.~-]+\z}
    WORD_SEPARATED_IDENTIFIER = %r{\A[A-Za-z]+(?:[_./-][A-Za-z0-9]+)+\z}
    UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
    MIN_GENERIC_VALUE_ENTROPY = 3.5

    FAILURE_INTRO = 'This PR adds lines that look like secrets:'
    FAILURE_INSTRUCTIONS_FORMAT = <<~MESSAGE
      Anything that ships in an app is effectively public. For each of these:

      - If it is not a secret, or it should not be in the repo, remove it.
      - If the app needs it, comment on this PR explaining why, and how it is scoped so it cannot be misused. Then add the `%s` label.
    MESSAGE
    WARNING_FORMAT = 'This PR adds lines that look like secrets, acknowledged with the `%s` label:'

    Finding = Struct.new(:file, :line, :kind)

    # Fails the PR when an added line looks like a secret, unless the PR has the override label, in which case it warns.
    #
    # @param override_label [String] The label that acknowledges the findings and turns the failure into a warning.
    # @param additional_patterns [Hash{String => Regexp}] Extra patterns to check, keyed by the kind of secret they match.
    # @param ignored_files [Array<String>] Glob patterns for files not to scan, matched with `File.fnmatch` (e.g. `**/fixtures/**`).
    # @return [void]
    def check_added_secrets(override_label:, additional_patterns: {}, ignored_files: [])
      findings = find_added_secrets(
        patterns: WELL_KNOWN_PATTERNS.merge(additional_patterns),
        ignored_files: ignored_files
      )
      return if findings.empty?

      table = findings_table(findings)

      if danger.github.pr_labels.any? { |label| label.casecmp?(override_label) }
        warn("#{format(WARNING_FORMAT, override_label)}\n\n#{table}")
      else
        failure("#{FAILURE_INTRO}\n\n#{table}\n\n#{format(FAILURE_INSTRUCTIONS_FORMAT, override_label)}")
      end
    end

    private

    def find_added_secrets(patterns:, ignored_files:)
      files = git_utils.added_and_modified_files.reject do |file|
        ignored_files.any? { |glob| File.fnmatch(glob, file, File::FNM_PATHNAME | File::FNM_EXTGLOB) }
      end

      files.flat_map do |file|
        added_lines_with_numbers(danger.git.diff_for_file(file).patch).filter_map do |content, line_number|
          kind = secret_kind(content, patterns)
          Finding.new(file, line_number, kind) if kind
        end
      end
    end

    # Returns [content, line number in the new file] for each added line.
    def added_lines_with_numbers(patch)
      added = []
      line_number = nil

      patch.each_line do |line|
        if (hunk = line.match(/\A@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@/))
          line_number = hunk[1].to_i
          next
        end
        next if line_number.nil?

        case line[0]
        when '+'
          added << [line[1..].chomp, line_number]
          line_number += 1
        when ' '
          line_number += 1
        end
      end

      added
    end

    def secret_kind(content, patterns)
      patterns.each { |kind, pattern| return kind if content.match?(pattern) }

      GENERIC_SECRET_KIND if generic_secret?(content)
    end

    def generic_secret?(content)
      content.scan(GENERIC_ASSIGNMENT).any? do |name, _quote, value|
        !name.match?(DIGEST_NAME) &&
          value.match?(TOKEN_CHARACTERS) &&
          value.match?(/[A-Za-z]/) &&
          value.match?(/\d/) &&
          !value.match?(PLACEHOLDER_HINTS) &&
          !value.match?(WORD_SEPARATED_IDENTIFIER) &&
          !value.match?(UUID) &&
          shannon_entropy(value) >= MIN_GENERIC_VALUE_ENTROPY
      end
    end

    def shannon_entropy(string)
      string.each_char.tally.values.sum do |count|
        probability = count.to_f / string.length
        -probability * Math.log2(probability)
      end
    end

    def findings_table(findings)
      rows = findings.map { |finding| "| `#{finding.file}` | #{finding.line} | #{finding.kind} |" }
      (['| File | Line | Looks like |', '| --- | --- | --- |'] + rows).join("\n")
    end
  end
end
