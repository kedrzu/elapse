# shellcheck shell=bash
# What scripts/release-build.sh and scripts/dmg.sh share: the environment a signed release needs,
# notarization, and the checks on the app a user ends up with. Source it from the repo root.

# Fails unless everything signing and notarization need is set.
require_apple_environment() {
  : "${APPLE_CERTIFICATE:?needs APPLE_CERTIFICATE (base64 .p12)}"
  : "${APPLE_CERTIFICATE_PASSWORD:?needs APPLE_CERTIFICATE_PASSWORD}"
  : "${APPLE_SIGNING_IDENTITY:?needs APPLE_SIGNING_IDENTITY}"
  : "${APPLE_ID:?needs APPLE_ID}"
  : "${APPLE_TEAM_ID:?needs APPLE_TEAM_ID}"
  : "${APPLE_PASSWORD:?needs APPLE_PASSWORD}"
  if [[ "$APPLE_SIGNING_IDENTITY" != "Developer ID Application: "* ]]; then
    echo "APPLE_SIGNING_IDENTITY is not a Developer ID Application identity" >&2
    return 1
  fi
}

# Fails unless the bundle at $1 carries version $2 in both keys.
check_version() {
  local plist="$1/Contents/Info.plist" short build
  short="$(plutil -extract CFBundleShortVersionString raw -o - "$plist")" || return 1
  build="$(plutil -extract CFBundleVersion raw -o - "$plist")" || return 1
  if [[ "$short" != "$2" || "$build" != "$2" ]]; then
    echo "$1 is version $short (build $build), not $2" >&2
    return 1
  fi
}

# Fails unless Gatekeeper takes $1 for notarized. The rest are spctl's arguments for its kind.
check_notarized() {
  local file="$1" assessment
  shift
  assessment="$(spctl --assess "$@" -vv "$file" 2>&1)" || {
    echo "$assessment" >&2
    return 1
  }
  echo "$assessment"
  if [[ "$assessment" != *"source=Notarized Developer ID"* ]]; then
    echo "spctl does not see $file as notarized with a Developer ID" >&2
    return 1
  fi
}

# Fails unless the app at $1 is sealed, notarized and of version $2. Each step is checked
# explicitly: `set -e` does not apply inside a function called as part of `||`.
check_notarized_app() {
  codesign --verify --strict --deep --verbose=2 "$1" || return 1
  check_notarized "$1" --type execute || return 1
  check_version "$1" "$2" || return 1
}

# Sends $1 to Apple and waits; anything but "Accepted" fails, with Apple's log. $2 is where the
# submission is recorded.
#
# notarytool takes the app-specific password only in argv or from a keychain profile; the owner
# chose the Apple ID + app-specific password, so --password is the one secret in argv.
notarize() {
  local file="$1" submission="$2" status=0 id result
  echo "▶ notarizing $file (this waits for Apple)"
  xcrun notarytool submit "$file" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_PASSWORD" --wait --timeout 30m --output-format plist >"$submission" || status=$?
  id="$(plutil -extract id raw -o - "$submission" 2>/dev/null || true)"
  result="$(plutil -extract status raw -o - "$submission" 2>/dev/null || true)"
  echo "notarization: status '${result:-unknown}', submission id '${id:-none}'"
  if [[ "$status" -ne 0 || "$result" != "Accepted" ]]; then
    echo "notarization failed (notarytool exit $status)" >&2
    if [[ -n "$id" ]]; then
      xcrun notarytool log "$id" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
        --password "$APPLE_PASSWORD" >&2 || echo "could not fetch the notarytool log" >&2
    fi
    return 1
  fi
}
