#!/usr/bin/env bash

set -euo pipefail

# Validation only, never merge: runs the release scan on public release archives with known contents.
# 8.23.1 shipped the Zendesk API token; 8.26.0.1 ships only the approved Firebase key.

echo "--- :pig_nose: Installing TruffleHog"
TRUFFLEHOG_DIR="$(mktemp -d)"
"$(dirname "${BASH_SOURCE[0]}")/install-trufflehog.sh" "$TRUFFLEHOG_DIR"
ruby --version

FAILURES=0

expect_exit() {
  local tag="$1" asset="$2" expected="$3"
  local archive="artifacts/$tag-$asset"

  echo "--- :arrow_down: Downloading $tag $asset"
  mkdir -p artifacts
  curl --fail --silent --show-error --location --output "$archive" \
    "https://github.com/Automattic/pocket-casts-ios/releases/download/$tag/$asset"

  echo "--- :lock: Scanning $tag $asset, expecting exit $expected"
  set +e
  ruby scripts/secret-scan/scan-archive --trufflehog "$TRUFFLEHOG_DIR/trufflehog" "$archive"
  local actual=$?
  set -e

  if [[ "$actual" -ne "$expected" ]]; then
    echo "^^^ +++ $tag $asset: expected exit $expected, got $actual"
    FAILURES=$((FAILURES + 1))
  fi
}

expect_exit 8.23.1 pocket-casts.xcarchive.zip 1
expect_exit 8.26.0.1 pocket-casts.xcarchive.zip 0
expect_exit 8.26.0.1 pocket-casts-tvos.xcarchive.zip 0

exit "$FAILURES"
