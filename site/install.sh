#!/bin/bash
# Installs Snowy (https://github.com/Elshod09K/snowy) into Applications.
#   curl -fsSL https://snowy.elshod.xyz/install.sh | bash
# It downloads the latest release from GitHub, checks it against the published SHA-256,
# checks the app's code signature is intact, and copies it into place. Nothing else is changed.
set -euo pipefail

base="https://github.com/Elshod09K/snowy/releases/latest/download"
zip="Snowy-macOS-arm64.zip"
dest="${SNOWY_INSTALL_DIR:-/Applications}"

[[ "$(uname -s)" == "Darwin" ]] || { echo "Snowy is a Mac app."; exit 1; }
[[ "$(uname -m)" == "arm64" ]] || { echo "This build needs an Apple Silicon Mac."; exit 1; }
major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 14 )) || { echo "Snowy needs macOS 14 or later."; exit 1; }
[[ -w "$dest" ]] || { dest="$HOME/Applications"; mkdir -p "$dest"; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
echo "Downloading Snowy..."
curl -fsSL "$base/$zip" -o "$work/$zip"
curl -fsSL "$base/$zip.sha256" -o "$work/$zip.sha256"
(cd "$work" && shasum -a 256 -c "$zip.sha256" >/dev/null) || { echo "The download does not match its checksum. Nothing was installed."; exit 1; }
ditto -x -k "$work/$zip" "$work"
codesign --verify --deep --strict "$work/Snowy.app" || { echo "The app's signature is broken. Nothing was installed."; exit 1; }

pkill -x Snowy 2>/dev/null || true
rm -rf "$dest/Snowy.app"
ditto "$work/Snowy.app" "$dest/Snowy.app"
echo "Installed $dest/Snowy.app"
[[ -n "${SNOWY_NO_OPEN:-}" ]] || open "$dest/Snowy.app"
echo "Look for the snowflake in the menu bar."
