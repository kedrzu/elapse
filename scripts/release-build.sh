#!/usr/bin/env bash
# Builds the release of Elapse: a universal (arm64 + x86_64) Release build signed with Developer ID,
# notarized, stapled and zipped.
#
#   scripts/release-build.sh X.Y.Z
#
# Needs in the environment: APPLE_CERTIFICATE (base64 .p12), APPLE_CERTIFICATE_PASSWORD,
# APPLE_SIGNING_IDENTITY ("Developer ID Application: … (TEAMID)"), APPLE_ID, APPLE_TEAM_ID and
# APPLE_PASSWORD (an app-specific password). The certificate lives in a temporary keychain
# (scripts/lib/keychain.sh) that is deleted on exit, with the user's search list restored.
#
# Output in build/release/: Elapse.app and Elapse-X.Y.Z.zip. Nothing counts as built until the app
# unzipped from the final zip passes `codesign --verify --strict --deep`, spctl assesses it as a
# notarized Developer ID app and its versions equal X.Y.Z. The appcast is scripts/appcast.sh's,
# the disk image scripts/dmg.sh's.
#
# The local `make build`/`make install` keep their Apple Development signature: this script builds
# into its own derived data (build/release-dd) with signing off and signs everything itself. That
# keeps com.apple.security.get-task-allow, which Xcode injects into a Development signature and
# notarization rejects, out of the app — it is signed with no entitlements at all.
#
# No secret value is printed, and none is passed in argv except notarytool's --password. Never run
# under `set -x`. Touches nothing outside the repo's build/ (never /Applications, never the running
# app).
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

trap keychain_cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

dd="build/release-dd"
out="build/release"
app="$out/Elapse.app"
zip="$out/Elapse-$version.zip"

echo "▶ xcodebuild Release $version (arm64 x86_64, unsigned)"
make build VERSION="$version" DD="$dd" \
  XCODEBUILD_FLAGS='-quiet ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO'

rm -rf "$out"
mkdir -p "$out"
ditto "$dd/Build/Products/Release/Elapse.app" "$app"

check_version "$app" "$version"

archs="$(lipo -archs "$app/Contents/MacOS/Elapse")"
if [[ " $archs " != *" arm64 "* || " $archs " != *" x86_64 "* ]]; then
  echo "the executable is '$archs', not universal" >&2
  exit 1
fi

# Sparkle.framework is the only nested code, and the signing below knows its layout. Anything new
# must be added there rather than slip through with someone else's signature.
nested="$(cd "$app/Contents" && find . -mindepth 2 -maxdepth 2 \( -path './Frameworks/*' -o -path './PlugIns/*' -o -path './XPCServices/*' -o -path './Library/*' -o -path './Helpers/*' \) | sort)"
if [[ "$nested" != "./Frameworks/Sparkle.framework" ]]; then
  echo "unexpected nested code in the bundle; sign it in scripts/release-build.sh:" >&2
  echo "$nested" >&2
  exit 1
fi

echo "▶ signing with Developer ID (temporary keychain)"
keychain_import_certificate

sign() {
  codesign --force --options runtime --timestamp --sign "$APPLE_SIGNING_IDENTITY" \
    --keychain "$KEYCHAIN" "$@"
}

# Inside-out, never --deep, in the order Sparkle's documentation gives. The XPC services are signed
# rather than removed (which a non-sandboxed app may do): it keeps the framework exactly as Sparkle
# ships it, so nothing depends on how Sparkle behaves with them missing. Autoupdate drops its ad
# hoc com.apple.application-identifier entitlement, as the documented command does; Downloader
# keeps its (empty) entitlements.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
sign "$sparkle/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/Versions/B/XPCServices/Downloader.xpc"
sign "$sparkle/Versions/B/Autoupdate"
sign "$sparkle/Versions/B/Updater.app"
sign "$sparkle"
# No --entitlements: Elapse needs none (no sandbox, no hardened-runtime exceptions), and signing
# with none is what guarantees no get-task-allow.
sign "$app"

codesign --verify --strict --deep --verbose=2 "$app"
entitlements="$(codesign -d --entitlements - --xml "$app" 2>/dev/null || true)"
if [[ "$entitlements" == *"get-task-allow"* ]]; then
  echo "the app is signed with com.apple.security.get-task-allow, which notarization rejects" >&2
  exit 1
fi

# Verifies the app unzipped from the zip — what a user downloads, not the folder it came from. With
# $1 = notarized, also asks Gatekeeper and checks the versions.
verify_zip() {
  local check status=0
  check="$(mktemp -d)"
  unzip -q "$zip" -d "$check" || status=$?
  if [[ "$status" -ne 0 ]]; then
    :
  elif [[ "${1:-}" == notarized ]]; then
    check_notarized_app "$check/Elapse.app" "$version" || status=$?
  else
    codesign --verify --strict --deep --verbose=2 "$check/Elapse.app" || status=$?
  fi
  rm -rf "$check"
  if [[ "$status" -ne 0 ]]; then
    echo "the app unzipped from $zip fails verification" >&2
    exit 1
  fi
}

# Without --norsrc, ditto adds AppleDouble ._ entries for local extended attributes (such as
# com.apple.provenance), which a plain `unzip` turns into files inside the bundle that break its
# seal.
zip_app() {
  rm -f "$zip"
  ditto -c -k --norsrc --keepParent "$app" "$zip"
}

zip_app
verify_zip

notarize "$zip" "$out/notarytool-submit.plist"
xcrun stapler staple "$app"
zip_app
verify_zip notarized

echo
echo "✓ Elapse $version"
echo "  archs:   $archs"
echo "  app:     $app"
echo "  zip:     $zip"
echo "  sha256:  $(shasum -a 256 "$zip" | cut -d' ' -f1)"
