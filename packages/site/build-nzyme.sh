#!/bin/sh
# Compiles the three nzyme packages the site's build loads: `@nzyme/vite-img` resolves to its unbuilt `dist/`, and
# Nuxt cannot load a module through the `source` export condition the CLI uses. The output is gitignored in nzyme.
#
# `--noCheck` with no ambient types, because this repository does not install the types nzyme's own build needs;
# nzyme type-checks itself. In dependency order.
set -eu
cd "$(dirname "$0")/../../nzyme/packages"
for package in types utils vite-img; do
    vite-img/node_modules/.bin/tsgo -p "$package/tsconfig.esm.json" --noCheck --types '' --composite false --incremental false
done
