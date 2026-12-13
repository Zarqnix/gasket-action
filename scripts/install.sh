#!/usr/bin/env bash
# Download the Gasket release named in GASKET_VERSION for this runner, check it against the
# SHA-256 pinned in checksums.txt, and unpack it into a fresh temporary folder.
set -euo pipefail

fail() { echo "::error title=Gasket::$1"; exit 1; }

case "$GASKET_VERSION" in
  v[0-9]*.[0-9]*.[0-9]*) ;;
  *) fail "version must look like v0.1.2 (got '$GASKET_VERSION')" ;;
esac

case "$(uname -s)/$(uname -m)" in
  Darwin/*) asset=gasket-macos-universal.tar.gz ;;
  Linux/x86_64) asset=gasket-linux-x86_64.tar.gz ;;
  Linux/aarch64 | Linux/arm64) asset=gasket-linux-aarch64.tar.gz ;;
  *) fail "Gasket has no release for $(uname -s) $(uname -m). Use a macOS or Linux runner." ;;
esac

want=$(awk -v v="$GASKET_VERSION" -v a="$asset" '$1 == v && $2 == a { print $3 }' "$ACTION_DIR/checksums.txt")
if [ -z "$want" ]; then
  if [ "${asset#gasket-linux}" != "$asset" ]; then
    fail "Gasket $GASKET_VERSION has no pinned Linux release in this action. Linux needs Gasket 0.1.2 or later, or use a macOS runner."
  fi
  fail "Gasket $GASKET_VERSION ($asset) is not pinned in this action's checksums.txt."
fi

dir=$(mktemp -d "${RUNNER_TEMP:-/tmp}/gasket.XXXXXX")
url="https://github.com/Zarqnix/gasket/releases/download/$GASKET_VERSION/$asset"
curl -fsSL --connect-timeout 10 --retry 3 --retry-connrefused -o "$dir/$asset" "$url" \
  || fail "could not download $url"

if command -v sha256sum >/dev/null 2>&1; then got=$(sha256sum "$dir/$asset" | awk '{print $1}')
else got=$(shasum -a 256 "$dir/$asset" | awk '{print $1}'); fi
[ "$got" = "$want" ] || fail "checksum mismatch for $asset: expected $want, got $got. Not using it."

tar -xzf "$dir/$asset" -C "$dir" gasket
chmod 0755 "$dir/gasket"
"$dir/gasket" --version
echo "bin=$dir/gasket" >> "$GITHUB_OUTPUT"
