#!/usr/bin/env bash

set -euo pipefail

echo "--- :package: Installing zip and unzip"
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq zip unzip > /dev/null

echo "--- :pig_nose: Installing TruffleHog"
"$(dirname "${BASH_SOURCE[0]}")/install-trufflehog.sh" /usr/local/bin

echo "--- :lock: Running the secret scan tests"
make secret_scan_test
