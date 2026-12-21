#!/usr/bin/env bash
set -euo pipefail

root="$(pwd)/build/editor-tools/editor-formatters"
mkdir -p "$root"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

fetch() {
  local spec="$1" archive="$2" integrity="$3"
  npm pack "$spec" --registry=https://registry.npmjs.org/ --ignore-scripts --pack-destination "$scratch" --quiet
  local digest
  digest="$(openssl dgst -sha512 -binary "$scratch/$archive" | base64 -w0)"
  test "$digest" = "$integrity"
}

fetch prettier@3.6.2 prettier-3.6.2.tgz I7AIg5boAr5R0FFtJ6rCfD+LFsWHp81dolrFD8S79U9tb8Az2nGrJncnMSnys+bpQJfRUzqs9hnA81OAA3hCuQ==
fetch @prettier/plugin-php@0.24.0 prettier-plugin-php-0.24.0.tgz x9l65fCE/pgoET6RQowgdgG8Xmzs44z6j6Hhg3coINCyCw9JBGJ5ZzMR2XHAM2jmAdbJAIgqB6cUn4/3W3XLTA==
fetch sql-formatter@15.6.10 sql-formatter-15.6.10.tgz 0bJOPQrRO/JkjQhiThVayq0hOKnI1tHI+2OTkmT7TGtc6kqS+V7kveeMzRW+RNQGxofmTmet9ILvztyuxv0cJQ==

extract() {
  tar -xOf "$scratch/$1" "package/$2" > "$root/$3"
}

extract prettier-3.6.2.tgz standalone.js prettier.js
extract prettier-3.6.2.tgz LICENSE prettier.LICENSE
for name in babel estree html postcss typescript yaml markdown; do
  extract prettier-3.6.2.tgz "plugins/$name.js" "$name.js"
done
extract prettier-plugin-php-0.24.0.tgz standalone.js php.js
extract prettier-plugin-php-0.24.0.tgz LICENSE php.LICENSE
extract sql-formatter-15.6.10.tgz dist/sql-formatter.min.js sql.js
extract sql-formatter-15.6.10.tgz LICENSE sql.LICENSE
