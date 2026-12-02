#!/usr/bin/env bash

set -euo pipefail

echo "--- :pig_nose: Installing TruffleHog"
TRUFFLEHOG_DIR="$(mktemp -d)"
"$(dirname "${BASH_SOURCE[0]}")/install-trufflehog.sh" "$TRUFFLEHOG_DIR"

echo "--- :lock: Scanning for credentials"
ruby scripts/secret-scan/scan --trufflehog "$TRUFFLEHOG_DIR/trufflehog" "$@"
