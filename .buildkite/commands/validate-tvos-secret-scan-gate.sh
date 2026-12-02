#!/usr/bin/env bash
# Validation only (do not merge): runs the real upload-tvos-app-store.sh with the TestFlight upload stubbed out,
# once on the built .ipa and once with a fake credential planted in it.

set -euo pipefail

UPLOAD_SCRIPT="$(dirname "${BASH_SOURCE[0]}")/upload-tvos-app-store.sh"
SHIMS="$(mktemp -d)"
export REAL_PATH="$PATH"

cat > "$SHIMS/bundle" <<'SHIM'
#!/usr/bin/env bash
if [[ "$*" == "exec fastlane upload_app_store_connect_build_to_testflight_tvos"* ]]; then
  echo "VALIDATION: TestFlight upload reached (stubbed)"
  exit 0
fi
PATH="$REAL_PATH" exec bundle "$@"
SHIM

cat > "$SHIMS/buildkite-agent" <<'SHIM'
#!/usr/bin/env bash
if [[ "${1:-} ${2:-} ${3:-}" == "artifact download artifacts/*.ipa" && -n "${TAMPERED_IPA:-}" ]]; then
  mkdir -p artifacts
  cp "$TAMPERED_IPA" artifacts/pocket-casts-tvos.ipa
  exit 0
fi
PATH="$REAL_PATH" exec buildkite-agent "$@"
SHIM
chmod +x "$SHIMS/bundle" "$SHIMS/buildkite-agent"

echo "+++ Clean build: the scan must pass and the upload must be reached"
set +e
PATH="$SHIMS:$PATH" "$UPLOAD_SCRIPT" 2>&1 | tee clean.log
clean_status=${PIPESTATUS[0]}
set -e
[[ $clean_status -eq 0 ]] || { echo "FAIL: clean run exited $clean_status"; exit 1; }
grep -q "approved finding(s), 0 not in the baseline" clean.log || { echo "FAIL: clean run did not report a passing scan"; exit 1; }
grep -q "VALIDATION: TestFlight upload reached" clean.log || { echo "FAIL: clean run did not reach the upload"; exit 1; }
echo "PASS: clean build scanned and reached the upload"

echo "+++ Planted credential: the scan must fail and the upload must not be reached"
work="$(mktemp -d)"
app_dir="$work/Payload/Pocket Casts TV App.app"
mkdir -p "$app_dir"
cp artifacts/pocket-casts-tvos.ipa "$work/tampered.ipa"
printf 'https://example.zendesk.com/api/v2\nFakeZendeskTokenForSecretScanTests0000AB\n' > "$app_dir/validation-token.txt"
(cd "$work" && zip -q tampered.ipa "Payload/Pocket Casts TV App.app/validation-token.txt")

set +e
TAMPERED_IPA="$work/tampered.ipa" PATH="$SHIMS:$PATH" "$UPLOAD_SCRIPT" 2>&1 | tee tampered.log
tampered_status=${PIPESTATUS[0]}
set -e
[[ $tampered_status -ne 0 ]] || { echo "FAIL: tampered run exited 0"; exit 1; }
grep -q "UNAPPROVED  ZendeskShapedToken  .*  Pocket Casts TV App.app/validation-token.txt" tampered.log || { echo "FAIL: tampered run did not flag the planted token"; exit 1; }
if grep -q "VALIDATION: TestFlight upload reached" tampered.log; then echo "FAIL: tampered run reached the upload"; exit 1; fi
echo "PASS: planted credential failed the scan (exit $tampered_status) before the upload"
