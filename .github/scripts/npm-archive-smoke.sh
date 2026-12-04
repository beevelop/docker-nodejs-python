#!/bin/sh
set -eu

workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT
export npm_config_cache="$workdir/npm-cache"
cd "$workdir"

mkdir package modified consumer
printf '%s\n' '{"name":"npm-archive-smoke","version":"1.0.0","main":"index.js","bin":"index.js"}' > package/package.json
printf '%s\n' '#!/usr/bin/env node' 'module.exports = "archive smoke";' > package/index.js
npm pack --offline --ignore-scripts --pack-destination "$workdir" ./package
archive="$workdir/npm-archive-smoke-1.0.0.tgz"

printf '%s\n' '{"name":"npm-archive-consumer","version":"1.0.0","private":true}' > consumer/package.json
npm install --prefix consumer --offline --ignore-scripts --no-audit --no-fund "$archive"
node -e 'if (require("./consumer/node_modules/npm-archive-smoke") !== "archive smoke") process.exit(1)'
test -x consumer/node_modules/npm-archive-smoke/index.js

cp package/package.json modified/package.json
printf '%s\n' '#!/usr/bin/env node' 'module.exports = "second archive";' > modified/index.js
npm pack --offline --ignore-scripts --pack-destination "$workdir/modified" ./modified
npm diff --offline --ignore-scripts --diff-name-only \
    --diff="file:$archive" --diff="file:$workdir/modified/$(basename "$archive")" > diff.txt
grep -Fx index.js diff.txt

npm_cli=$(readlink -f "$(command -v npm)")
npm_dir=$(dirname "$(dirname "$npm_cli")")
npm ls --prefix "$npm_dir" tar --all
# npm 10 resolves a separate pacote bundle from its audit calculator.
node --input-type=module - "$npm_dir" "$archive" <<'JS'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { createRequire } from 'node:module'
import { resolve } from 'node:path'

const [npmDir, archivePath] = process.argv.slice(2)
const calculatorRequire = createRequire(`${npmDir}/node_modules/@npmcli/metavuln-calculator/package.json`)
const pacote = calculatorRequire('pacote')
const destination = resolve('calculator-pacote')
await pacote.extract(`file:${archivePath}`, destination, { cache: process.env.npm_config_cache })
assert.match(await readFile(`${destination}/index.js`, 'utf8'), /archive smoke/)
JS
node_version=$(node -p 'process.versions.node')
header="node-v$node_version/include/node/node.h"
mkdir -p "headers/$(dirname "$header")"
printf '%s\n' '#define BEEVELOP_NPM_ARCHIVE_SMOKE 1' > "headers/$header"
tar -C headers -czf node-headers-smoke.tgz "node-v$node_version"
node "$npm_dir/node_modules/node-gyp/bin/node-gyp.js" install "$node_version" \
    --devdir="$workdir/gyp-cache" --tarball="$workdir/node-headers-smoke.tgz"
grep -Fx '#define BEEVELOP_NPM_ARCHIVE_SMOKE 1' "gyp-cache/$node_version/include/node/node.h"
