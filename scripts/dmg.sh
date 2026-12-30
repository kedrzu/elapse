#!/usr/bin/env bash
# Builds build/release/Elapse.dmg, what people download by hand: a window with Elapse and a link to
# Applications. Signed with Developer ID, notarized and stapled. Homebrew and Sparkle take the zip.
#
#   scripts/dmg.sh X.Y.Z    after scripts/release-build.sh X.Y.Z, whose stapled app goes inside
#
# The name has no version, so releases/latest/download/Elapse.dmg is always the newest one.
#
# Needs python3 (3.11+) and the environment scripts/release-build.sh needs. The layout is dmgbuild's
# (packaging/dmg.py), installed into build/ from packaging/dmg-requirements.txt. That is foreign code
# in a job that holds the signing secrets: the pinned hashes keep it from changing, and it runs
# without the secrets in its environment.
#
# The app inside is stapled on its own, though Apple would notarize it along with the image: dragged
# out of an image, it takes only its own ticket along, and needs it to open with no network.
#
# Nothing counts as built until Gatekeeper accepts the image and the app inside it passes the checks
# of the app in the zip. Never run under `set -x`. Touches nothing outside build/.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=scripts/lib/keychain.sh
source scripts/lib/keychain.sh
# shellcheck source=scripts/lib/release-app.sh
source scripts/lib/release-app.sh

if [[ $# -ne 1 || ! "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "usage: $0 X.Y.Z" >&2
  exit 2
fi
version="$1"
require_apple_environment

out="build/release"
app="$out/Elapse.app"
dmg="$out/Elapse.dmg"
venv="build/dmg-venv"
mounted=""

cleanup() {
  if [[ -n "$mounted" ]]; then
    hdiutil detach "$mounted" -quiet || hdiutil detach "$mounted" -force -quiet \
      || echo "warning: could not detach $mounted" >&2
    rmdir "$mounted" 2>/dev/null || true
    mounted=""
  fi
  keychain_cleanup
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

[[ -d "$app" ]] || {
  echo "$app does not exist: run scripts/release-build.sh $version first" >&2
  exit 1
}
check_notarized_app "$app" "$version"

without_secrets() {
  env -u APPLE_CERTIFICATE -u APPLE_CERTIFICATE_PASSWORD -u APPLE_SIGNING_IDENTITY \
    -u APPLE_ID -u APPLE_TEAM_ID -u APPLE_PASSWORD "$@"
}

echo "▶ laying out $dmg"
rm -rf "$venv" "$dmg"
without_secrets python3 -m venv "$venv"
without_secrets "$venv/bin/pip" install --quiet --disable-pip-version-check --only-binary :all: \
  --require-hashes -r packaging/dmg-requirements.txt
without_secrets "$venv/bin/dmgbuild" -s packaging/dmg.py -D app="$app" \
  -D background=packaging/dmg-background.tiff Elapse "$dmg"

echo "▶ signing with Developer ID (temporary keychain)"
keychain_import_certificate
codesign --timestamp --sign "$APPLE_SIGNING_IDENTITY" --keychain "$KEYCHAIN" "$dmg"

notarize "$dmg" "$out/notarytool-submit-dmg.plist"
xcrun stapler staple "$dmg"

# Without the context spctl rejects every disk image, whatever its signature.
check_notarized "$dmg" --type open --context context:primary-signature
mounted="$(mktemp -d)"
hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$mounted" >/dev/null
check_notarized_app "$mounted/Elapse.app" "$version"
if [[ "$(readlink "$mounted/Applications")" != /Applications ]]; then
  echo "$dmg has no link to /Applications" >&2
  exit 1
fi

echo
echo "✓ $dmg, Elapse $version"
echo "  sha256:  $(shasum -a 256 "$dmg" | cut -d' ' -f1)"
