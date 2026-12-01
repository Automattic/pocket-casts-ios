#!/bin/bash -eu

if "$(dirname "${BASH_SOURCE[0]}")/should-skip-job.sh" --job-type build; then
  exit 0
fi

"$(dirname "${BASH_SOURCE[0]}")/shared_setup.sh"

echo "--- :pig_nose: Installing TruffleHog"
trufflehog_dir="$(mktemp -d)"
"$(dirname "${BASH_SOURCE[0]}")/install-trufflehog.sh" "$trufflehog_dir"

echo "--- Build & Test"
bundle exec fastlane test trufflehog:"$trufflehog_dir/trufflehog"

save_swiftpm_cache --package-resolved Modules/Package.resolved
