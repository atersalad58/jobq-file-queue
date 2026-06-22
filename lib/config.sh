#!/usr/bin/env bash
# shellcheck shell=bash

jobq_defaults() {
  JOBQ_ROOT="${JOBQ_ROOT:-.jobq}"
  JOBQ_LOCK_TIMEOUT="${JOBQ_LOCK_TIMEOUT:-10}"
  JOBQ_MAX_ATTEMPTS="${JOBQ_MAX_ATTEMPTS:-3}"
  if [ -z "${JOBQ_OWNER:-}" ]; then
    JOBQ_OWNER="$(id -un 2>/dev/null || printf 'local')"
  fi
}

jobq_load_config() {
  local file="${1:-}"
  jobq_defaults
  [ -n "$file" ] || return 0
  if [ ! -f "$file" ]; then
    printf 'config not found: %s\n' "$file" >&2
    return 2
  fi
  local assignments
  assignments="$(python3 - "$file" <<'PY'
import shlex
import sys

path = sys.argv[1]
for raw in open(path, encoding='utf-8'):
    line = raw.strip()
    if not line or line.startswith('#'):
        continue
    if ':' not in line:
        raise SystemExit('bad yaml line: ' + line)
    key, value = line.split(':', 1)
    key = key.strip()
    value = value.strip()
    if not key or not value:
        continue
    name = 'JOBQ_' + key.upper()
    print(name + '=' + shlex.quote(value))
PY
)" || return 2
  eval "$assignments"
}
