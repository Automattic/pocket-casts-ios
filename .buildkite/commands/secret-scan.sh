#!/usr/bin/env bash

set -euo pipefail

scan_shipped_secrets --baseline scripts/secret-scan/baseline.yml "$@"
