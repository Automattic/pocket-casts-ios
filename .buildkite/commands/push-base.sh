#!/usr/bin/env bash
set -euo pipefail

# Only the default pipeline on trunk can use a push comparison.
[[ ${BUILDKITE_PULL_REQUEST:-} == false && ${BUILDKITE_BRANCH:-} == trunk ]] || exit 1
[[ ${PIPELINE:-pipeline.yml} == pipeline.yml && -z ${BUILDKITE_TAG:-} ]] || exit 1
[[ ${POCKET_CASTS_CI_FULL_BUILD:-} != 1 ]] || exit 1

# Print the previous push tip only when the webhook describes this checkout.
# API and triggered recovery builds can supply a known-good ancestor instead.
head=$(git rev-parse HEAD)
case "${BUILDKITE_SOURCE:-}" in
  webhook)
    base=$(buildkite-agent meta-data get buildkite:webhook | jq -er --arg head "$head" --arg branch "$BUILDKITE_BRANCH" '
      select(.ref == "refs/heads/\($branch)" and .after == $head and .forced == false)
      | .before | select(test("^[0-9a-f]{40}$"))
    ')
    ;;
  api|trigger_job)
    [[ -n ${CI_CHANGED_FILES_BASE:-} ]] || exit 1
    base=$(git rev-parse --quiet --verify --end-of-options "${CI_CHANGED_FILES_BASE}^{commit}")
    ;;
  *) exit 1 ;;
esac
[[ "$base" != "$head" ]] || exit 1
git merge-base --is-ancestor "$base" "$head"

message=$(git log -1 --format=%B "$base")
if grep -qiE '\[(ci[ -]skip|skip[ -]ci)\]' <<< "$message"; then
  exit 1
fi

# A cancelled build can leave app changes untested even on a docs-only push.
# Require the previous tip's overall Buildkite status. A missing status or API error runs all jobs.
if [[ $BUILDKITE_SOURCE == webhook ]]; then
  curl -fsS --max-time 5 "https://api.github.com/repos/Automattic/pocket-casts-ios/commits/$base/status" |
    jq -e 'any(.statuses[]; .context == "buildkite/pocket-casts-ios" and .state == "success")' >/dev/null
fi
echo "$base"
