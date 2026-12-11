#!/usr/bin/env bash

set -euo pipefail

INSTALL_DIR="${1:?Usage: install-trufflehog.sh INSTALL_DIR}"
# When bumping, check whether `scripts/secret-scan/binary_inputs.rb` still needs its Mach-O strings pre-pass.
VERSION=3.99.7

case "$(uname -s)-$(uname -m)" in
  Darwin-arm64)
    PLATFORM=darwin_arm64
    SHA256=5540ef352fc88b1f580e91603689782c0107ca7d4a96c1aeb2714b3a98c766ce
    ;;
  Darwin-x86_64)
    PLATFORM=darwin_amd64
    SHA256=6bdbc7b0aaeefcb50275036b49be1a3561b3c2e5902879300339abf9c64914c0
    ;;
  Linux-x86_64)
    PLATFORM=linux_amd64
    SHA256=bdbea0508e439b144f49de14e775908de5f902f3d14ea7ae8354bae72b0b72ef
    ;;
  Linux-aarch64)
    PLATFORM=linux_arm64
    SHA256=3060f7c9f18c70afdc432984cacabdd1e9103729b5d5fee7fb6755a90d1c59d4
    ;;
  *)
    echo "Unsupported platform: $(uname -s)-$(uname -m)" >&2
    exit 1
    ;;
esac

TARBALL="trufflehog_${VERSION}_${PLATFORM}.tar.gz"
DOWNLOAD_DIR="$(mktemp -d)"
trap 'rm -r "$DOWNLOAD_DIR"' EXIT

curl --fail --silent --show-error --location \
  --output "$DOWNLOAD_DIR/$TARBALL" \
  "https://github.com/trufflesecurity/trufflehog/releases/download/v${VERSION}/${TARBALL}"

if command -v sha256sum > /dev/null; then
  ACTUAL="$(sha256sum "$DOWNLOAD_DIR/$TARBALL" | cut -d ' ' -f 1)"
else
  ACTUAL="$(shasum -a 256 "$DOWNLOAD_DIR/$TARBALL" | cut -d ' ' -f 1)"
fi
if [[ "$ACTUAL" != "$SHA256" ]]; then
  echo "Checksum mismatch for $TARBALL: expected $SHA256, got $ACTUAL" >&2
  exit 1
fi

mkdir -p "$INSTALL_DIR"
tar -xzf "$DOWNLOAD_DIR/$TARBALL" -C "$INSTALL_DIR" trufflehog
"$INSTALL_DIR/trufflehog" --version
