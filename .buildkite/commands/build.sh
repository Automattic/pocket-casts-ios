#!/bin/bash -eu

"$(dirname "${BASH_SOURCE[0]}")/shared_setup.sh"

echo "--- Build & Test"
bundle exec fastlane test apps_zip_path:artifacts/pocket-casts-debug-apps.zip

save_swiftpm_cache --package-resolved Modules/Package.resolved

echo "+++ :swift: Concurrency Warnings"
scripts/concurrency-warnings/check.rb scripts/concurrency-warnings/baseline-ios.json artifacts/build-logs/*.log
