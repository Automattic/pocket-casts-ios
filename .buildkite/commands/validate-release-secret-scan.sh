#!/usr/bin/env bash

set -euo pipefail

# Validation only, never merge.
#
# `release`: runs the real `release-secret-scan.sh` on public release archives with known contents,
# plus an `.ipa` rebuilt from each, stubbing only `checkout_release_branch` (so this branch's code runs)
# and `buildkite-agent artifact download` (so it serves those files instead of a release build's).
# 8.23.1 shipped the Zendesk token; 8.26.0.1 ships only the approved Firebase key.
#
# `tvos-upload`: scans this build's tvOS App Store `.ipa` exactly as `upload-tvos-app-store.sh` does,
# without uploading it.

MODE="${1:?Usage: validate-release-secret-scan.sh release|tvos-upload}"
FAILURES=0

fail() {
  echo "^^^ +++ $1"
  FAILURES=$((FAILURES + 1))
}

expect_line() {
  local output="$1" line="$2" label="$3"
  if ! grep -qxF -- "$line" <<< "$output"; then
    fail "$label: missing line '$line'"
  fi
}

run_release_case() {
  local tag="$1" platform="$2" expected="$3" name output status
  case "$platform" in
    ios) name=pocket-casts ;;
    tvos) name=pocket-casts-tvos ;;
  esac

  local fixtures="$WORK/$tag-$platform"
  mkdir -p "$fixtures"
  echo "--- :arrow_down: Downloading $tag $name.xcarchive.zip and rebuilding its .ipa"
  curl --fail --silent --show-error --location --output "$fixtures/$name.xcarchive.zip" \
    "https://github.com/Automattic/pocket-casts-ios/releases/download/$tag/$name.xcarchive.zip"
  local unpacked="$WORK/unpacked-$tag-$platform"
  unzip -q "$fixtures/$name.xcarchive.zip" -d "$unpacked"
  mkdir "$unpacked/Payload"
  cp -R "$unpacked"/*.xcarchive/Products/Applications/*.app "$unpacked/Payload/"
  ditto -c -k --keepParent "$unpacked/Payload" "$fixtures/$name.ipa"
  rm -rf "$unpacked" artifacts

  echo "--- :lock: release-secret-scan.sh $tag $platform, expecting exit $expected"
  status=0
  output="$(VALIDATION_FIXTURES="$fixtures" PATH="$STUBS:$PATH" .buildkite/commands/release-secret-scan.sh "$tag" "$platform" 2>&1)" || status=$?
  echo "$output"

  if [[ "$status" -ne "$expected" ]]; then
    fail "$tag $platform: expected exit $expected, got $status"
  fi
  RELEASE_OUTPUT="$output"
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

case "$MODE" in
  release)
    STUBS="$WORK/stubs"
    mkdir -p "$STUBS"
    cat > "$STUBS/checkout_release_branch" <<'EOF'
#!/usr/bin/env bash
echo "stub: not checking out release/$1, so the scan runs on this branch's code"
EOF
    cat > "$STUBS/buildkite-agent" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$*" != "artifact download "*" --step release_build" ]]; then
  echo "stub buildkite-agent: unexpected call: $*" >&2
  exit 64
fi
mkdir -p "$4/$(dirname "$3")"
cp "$VALIDATION_FIXTURES/$(basename "$3")" "$4/$3"
EOF
    chmod +x "$STUBS"/*

    run_release_case 8.23.1 ios 1
    expect_line "$RELEASE_OUTPUT" "  UNAPPROVED  ZendeskShapedToken  85b9cb4d17856f9a  Applications/podcasts.app/podcasts" "8.23.1 archive"
    expect_line "$RELEASE_OUTPUT" "  UNAPPROVED  ZendeskShapedToken  85b9cb4d17856f9a  podcasts.app/podcasts" "8.23.1 .ipa"

    run_release_case 8.26.0.1 ios 0
    expect_line "$RELEASE_OUTPUT" "  approved    GoogleGeminiAPIKey  801f359e12cc1b1c  Applications/podcasts.app/GoogleService-Info.plist" "8.26.0.1 archive"
    expect_line "$RELEASE_OUTPUT" "  approved    GoogleGeminiAPIKey  801f359e12cc1b1c  podcasts.app/GoogleService-Info.plist" "8.26.0.1 .ipa"

    run_release_case 8.26.0.1 tvos 0
    expect_line "$RELEASE_OUTPUT" "  approved    GoogleGeminiAPIKey  801f359e12cc1b1c  Applications/Pocket Casts TV App.app/GoogleService-Info.plist" "8.26.0.1 tvOS archive"
    ;;
  tvos-upload)
    echo "--- :arrow_down: Downloading this build's tvOS App Store .ipa"
    buildkite-agent artifact download "artifacts/*.ipa" . --step build_tvos_app_store
    ls -l artifacts/pocket-casts-tvos.ipa

    status=0
    output="$(.buildkite/commands/secret-scan.sh artifacts/pocket-casts-tvos.ipa 2>&1)" || status=$?
    echo "$output"
    if [[ "$status" -ne 0 ]]; then
      fail "tvOS .ipa: expected exit 0, got $status"
    fi
    expect_line "$output" "--- :lock: Scanning for shipped credentials" "tvOS .ipa"
    if ! grep -q ' not in the baseline\.$' <<< "$output"; then
      fail "tvOS .ipa: no scan summary"
    fi
    ;;
  *)
    echo "Unknown mode: $MODE" >&2
    exit 1
    ;;
esac

if [[ "$FAILURES" -gt 0 ]]; then
  echo "$FAILURES check(s) failed"
  exit 1
fi
echo "All checks passed"
