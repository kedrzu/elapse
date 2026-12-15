#!/usr/bin/env bash
# Renders the Homebrew cask from packaging/elapse.rb.tmpl into build/release/elapse.rb and checks
# its Ruby syntax (and `brew style`, where brew is installed).
#
#   scripts/cask.sh X.Y.Z <sha256>    the release's version and the sha256 of its zip
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [[ $# -ne 2 ]]; then
  echo "usage: $0 X.Y.Z <sha256>" >&2
  exit 2
fi
version="$1" sha256="$2"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "'$version' is not an X.Y.Z version" >&2
  exit 1
fi
if [[ ! "$sha256" =~ ^[0-9a-f]{64}$ ]]; then
  echo "'$sha256' is not a sha256 (64 lowercase hex digits)" >&2
  exit 1
fi

out="build/release"
mkdir -p "$out"
cask="$out/elapse.rb"
sed -e "s/@VERSION@/$version/g" -e "s/@SHA256@/$sha256/g" packaging/elapse.rb.tmpl >"$cask"
if grep -q '@[A-Z0-9]*@' "$cask"; then
  echo "$cask still holds a placeholder" >&2
  exit 1
fi
ruby -c "$cask" >/dev/null
if command -v brew >/dev/null; then
  # brew applies its cask rules only to a file inside a Casks/ directory, as in the tap.
  style="$(mktemp -d)"
  trap 'rm -rf "$style"' EXIT
  mkdir "$style/Casks"
  cp "$cask" "$style/Casks/elapse.rb"
  brew style "$style/Casks/elapse.rb"
fi
echo "✓ $cask: elapse $version, sha256 $sha256"
