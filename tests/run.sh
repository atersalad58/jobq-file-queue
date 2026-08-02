#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/jobq.yml" <<YAML
root: $TMP/queue
lock_timeout: 1
max_attempts: 2
owner: tester
YAML

jobq() {
  "$ROOT/bin/jobq" --config "$TMP/jobq.yml" "$@"
}

count() {
  jobq status | awk -v state="$1" '$1 == state { print $2 }'
}

jobq init
id="$(jobq add 'build docs')"
[ -n "$id" ]
[ "$(count pending)" = "1" ]

claimed="$(jobq claim alice)"
[ "$claimed" = "$id" ]
[ "$(count claimed)" = "1" ]

jobq done "$id" >/dev/null
[ "$(count done)" = "1" ]

second="$(jobq add 'send mail')"
jobq claim bob >/dev/null
jobq fail "$second" >/dev/null
[ "$(count failed)" = "1" ]

if jobq claim carol >/dev/null 2>&1; then
  printf 'expected empty claim to fail\n' >&2
  exit 1
fi

listed="$(jobq list done)"
[ "$listed" = "$id" ]

printf 'ok\n'
