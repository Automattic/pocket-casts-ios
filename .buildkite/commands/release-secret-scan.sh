#!/usr/bin/env bash

set -euo pipefail

RELEASE_VERSION="${1:?RELEASE_VERSION parameter missing}"
RELEASE_PLATFORM="${2:-${RELEASE_PLATFORM:-}}"

case "$RELEASE_PLATFORM" in
  ios) ARTIFACT_NAME="pocket-casts" ;;
  tvos) ARTIFACT_NAME="pocket-casts-tvos" ;;
  *)
    echo "Unsupported RELEASE_PLATFORM: '$RELEASE_PLATFORM'. Expected 'ios' or 'tvos'." >&2
    exit 1
    ;;
esac

checkout_release_branch "$RELEASE_VERSION"

ARCHIVE_ZIP_PATH="artifacts/$ARTIFACT_NAME.xcarchive.zip"
IPA_PATH="artifacts/$ARTIFACT_NAME.ipa"

echo "--- :arrow_down: Downloading the archive and the .ipa"
buildkite-agent artifact download "$ARCHIVE_ZIP_PATH" . --step release_build
buildkite-agent artifact download "$IPA_PATH" . --step release_build

"$(dirname "${BASH_SOURCE[0]}")/secret-scan.sh" "$ARCHIVE_ZIP_PATH" "$IPA_PATH"
