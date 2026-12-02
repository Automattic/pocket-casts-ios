#!/bin/bash -eu

if "$(dirname "${BASH_SOURCE[0]}")/should-skip-job.sh" --job-type build; then
  buildkite-agent meta-data set debug-apps-not-built true
  exit 0
fi

"$(dirname "${BASH_SOURCE[0]}")/shared_setup.sh"

echo "--- Build & Test"
bundle exec fastlane test apps_zip_path:artifacts/pocket-casts-debug-apps.zip

save_swiftpm_cache --package-resolved Modules/Package.resolved
