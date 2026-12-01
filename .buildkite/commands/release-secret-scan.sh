#!/usr/bin/env bash

set -euo pipefail

RELEASE_VERSION="${1:?RELEASE_VERSION parameter missing}"
RELEASE_PLATFORM="${2:-${RELEASE_PLATFORM:-}}"

case "$RELEASE_PLATFORM" in
  ios) ARCHIVE_ZIP_PATH="artifacts/pocket-casts.xcarchive.zip" ;;
  tvos) ARCHIVE_ZIP_PATH="artifacts/pocket-casts-tvos.xcarchive.zip" ;;
  *)
    echo "Unsupported RELEASE_PLATFORM: '$RELEASE_PLATFORM'. Expected 'ios' or 'tvos'." >&2
    exit 1
    ;;
esac

checkout_release_branch "$RELEASE_VERSION"

echo "--- :arrow_down: Downloading the archive"
buildkite-agent artifact download "$ARCHIVE_ZIP_PATH" . --step release_build

echo "--- :pig_nose: Installing TruffleHog"
TRUFFLEHOG_DIR="$(mktemp -d)"
"$(dirname "${BASH_SOURCE[0]}")/install-trufflehog.sh" "$TRUFFLEHOG_DIR"

echo "--- :lock: Scanning the archive for credentials"
ruby scripts/secret-scan/scan-archive --trufflehog "$TRUFFLEHOG_DIR/trufflehog" "$ARCHIVE_ZIP_PATH"
