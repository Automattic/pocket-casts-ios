#!/usr/bin/env bash

set -euo pipefail

echo "--- :package: Installing unzip"
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq unzip > /dev/null

echo "--- :arrow_down: Downloading the debug apps"
buildkite-agent artifact download artifacts/pocket-casts-debug-apps.zip . --step build_and_test

"$(dirname "${BASH_SOURCE[0]}")/secret-scan.sh" artifacts/pocket-casts-debug-apps.zip
