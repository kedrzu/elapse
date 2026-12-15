#!/usr/bin/env bash
# Writes build/release/appcast.xml for the zip scripts/release-build.sh made, and verifies it.
#
#   scripts/appcast.sh X.Y.Z [--notes <file.md>]
#
# One <item>, for build/release/Elapse-X.Y.Z.zip only: the feed is the appcast attached to the
# latest GitHub Release (SUFeedURL), so each release's appcast offers that release alone. --notes
# takes the Markdown `bun elapse release plan --notes` writes; Sparkle 2.11 renders it from
# <description sparkle:format="markdown">.
#
# Needs SPARKLE_PRIVATE_KEY (the base64 key `generate_keys -x` exports). It reaches sign_update on
# stdin (`--ed-key-file -`), never argv. sign_update is the one from the Sparkle package the build
# resolved, so it is the same version as the framework in the app.
#
# Then Tools/VerifyAppcast.swift checks the result against the app unzipped from the zip: the
# signature verifies under the SUPublicEDKey that ships, and the versions match the bundle's.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

usage() {
  echo "usage: $0 X.Y.Z [--notes <file.md>]" >&2
  exit 2
}
[[ $# -ge 1 && "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || usage
version="$1"
shift
notes=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --notes)
      [[ $# -ge 2 ]] || usage
      notes="$2"
      shift 2
      ;;
    *) usage ;;
  esac
done
if [[ -n "$notes" && ! -f "$notes" ]]; then
  echo "$notes does not exist" >&2
  exit 1
fi

: "${SPARKLE_PRIVATE_KEY:?needs SPARKLE_PRIVATE_KEY}"

out="build/release"
zip="$out/Elapse-$version.zip"
appcast="$out/appcast.xml"
sign_update="${SPARKLE_BIN:-build/release-dd/SourcePackages/artifacts/sparkle/Sparkle/bin}/sign_update"
[[ -f "$zip" ]] || {
  echo "$zip does not exist: run scripts/release-build.sh $version first" >&2
  exit 1
}
[[ -x "$sign_update" ]] || {
  echo "$sign_update does not exist: run scripts/release-build.sh first, or set SPARKLE_BIN" >&2
  exit 1
}

# Escapes text for XML content and attribute values.
xml_escape() {
  sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g' -e "s/'/\&apos;/g"
}

signature="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$sign_update" --ed-key-file - -p "$zip")"
if [[ ! "$signature" =~ ^[A-Za-z0-9+/]+=*$ ]]; then
  echo "sign_update did not print a base64 signature" >&2
  exit 1
fi
length="$(stat -f %z "$zip")"
url="https://github.com/kedrzu/elapse/releases/download/v$version/$(basename "$zip")"
pub_date="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"

{
  cat <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Elapse</title>
    <link>https://github.com/kedrzu/elapse</link>
    <item>
      <title>$(printf 'Elapse %s' "$version" | xml_escape)</title>
      <pubDate>$pub_date</pubDate>
      <link>$(printf '%s' "https://github.com/kedrzu/elapse/releases/tag/v$version" | xml_escape)</link>
      <sparkle:version>$version</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
EOF
  if [[ -n "$notes" ]]; then
    printf '      <description sparkle:format="markdown">'
    xml_escape <"$notes"
    printf '</description>\n'
  fi
  cat <<EOF
      <enclosure url="$(printf '%s' "$url" | xml_escape)" length="$length" type="application/octet-stream" sparkle:edSignature="$(printf '%s' "$signature" | xml_escape)"/>
    </item>
  </channel>
</rss>
EOF
} >"$appcast"
xmllint --noout "$appcast"

check="$(mktemp -d)"
trap 'rm -rf "$check"' EXIT
unzip -q "$zip" -d "$check"
swift Tools/VerifyAppcast.swift "$appcast" "$zip" "$check/Elapse.app"

echo "✓ $appcast: Elapse $version, $length bytes"
