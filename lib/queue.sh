#!/usr/bin/env bash
# shellcheck shell=bash

jobq_paths() {
  JOBQ_PENDING="$JOBQ_ROOT/pending"
  JOBQ_CLAIMED="$JOBQ_ROOT/claimed"
  JOBQ_DONE="$JOBQ_ROOT/done"
  JOBQ_FAILED="$JOBQ_ROOT/failed"
  JOBQ_LOCKS="$JOBQ_ROOT/locks"
}

jobq_init() {
  jobq_paths
  mkdir -p "$JOBQ_PENDING" "$JOBQ_CLAIMED" "$JOBQ_DONE" "$JOBQ_FAILED" "$JOBQ_LOCKS"
}

jobq_lock() {
  jobq_paths
  local lock="$JOBQ_LOCKS/queue.lock"
  local waited=0
  while ! mkdir "$lock" 2>/dev/null; do
    if [ "$waited" -ge "$JOBQ_LOCK_TIMEOUT" ]; then
      printf 'queue lock timeout\n' >&2
      return 1
    fi
    sleep 1
    waited=$((waited + 1))
  done
  JOBQ_LOCK_HELD="$lock"
  trap 'jobq_unlock' EXIT INT TERM
}

jobq_unlock() {
  if [ -n "${JOBQ_LOCK_HELD:-}" ]; then
    rmdir "$JOBQ_LOCK_HELD" 2>/dev/null || true
    JOBQ_LOCK_HELD=""
  fi
}

jobq_new_id() {
  printf '%s-%s-%s' "$(date +%s)" "$$" "${RANDOM:-0}"
}

jobq_add() {
  local payload="${1:-}"
  jobq_init
  if [ -z "$payload" ] && [ ! -t 0 ]; then
    payload="$(cat)"
  fi
  if [ -z "$payload" ]; then
    printf 'empty job\n' >&2
    return 2
  fi
  local id tmp
  id="$(jobq_new_id)"
  tmp="$JOBQ_PENDING/.$id.tmp"
  printf '%s\n' "$payload" > "$tmp"
  mv "$tmp" "$JOBQ_PENDING/$id.job"
  printf '%s\n' "$id"
}

jobq_claim() {
  local owner="${1:-$JOBQ_OWNER}"
  jobq_init
  jobq_lock || return 1
  local -a pending
  shopt -s nullglob
  pending=("$JOBQ_PENDING"/*.job)
  shopt -u nullglob
  if [ "${#pending[@]}" -eq 0 ]; then
    jobq_unlock
    return 1
  fi
  local src="${pending[0]}"
  local id
  id="$(basename "$src" .job)"
  mv "$src" "$JOBQ_CLAIMED/$id.job" || { jobq_unlock; return 1; }
  printf '%s\n' "$owner" > "$JOBQ_CLAIMED/$id.owner"
  jobq_unlock
  printf '%s\n' "$id"
}

jobq_done() {
  local id="${1:-}"
  jobq_paths
  if [ -z "$id" ]; then
    printf 'job id required\n' >&2
    return 2
  fi
  local src="$JOBQ_CLAIMED/$id.job"
  if [ ! -f "$src" ]; then
    printf 'not claimed: %s\n' "$id" >&2
    return 2
  fi
  mv "$src" "$JOBQ_DONE/$id.job"
  rm -f "$JOBQ_CLAIMED/$id.owner"
  printf '%s\n' "$id"
}

jobq_fail() {
  local id="${1:-}"
  jobq_paths
  if [ -z "$id" ]; then
    printf 'job id required\n' >&2
    return 2
  fi
  local src="$JOBQ_CLAIMED/$id.job"
  if [ ! -f "$src" ]; then
    printf 'not claimed: %s\n' "$id" >&2
    return 2
  fi
  mv "$src" "$JOBQ_FAILED/$id.job"
  rm -f "$JOBQ_CLAIMED/$id.owner"
  printf '%s\n' "$id"
}

jobq_list() {
  local state="${1:-pending}"
  local dir
  jobq_paths
  case "$state" in
    pending) dir="$JOBQ_PENDING" ;;
    claimed) dir="$JOBQ_CLAIMED" ;;
    done) dir="$JOBQ_DONE" ;;
    failed) dir="$JOBQ_FAILED" ;;
    *)
      printf 'unknown state: %s\n' "$state" >&2
      return 2
      ;;
  esac
  local f
  for f in "$dir"/*.job; do
    [ -e "$f" ] || continue
    basename "$f" .job
  done | sort
}

jobq_status() {
  local state dir count f
  jobq_paths
  for state in pending claimed done failed; do
    case "$state" in
      pending) dir="$JOBQ_PENDING" ;;
      claimed) dir="$JOBQ_CLAIMED" ;;
      done) dir="$JOBQ_DONE" ;;
      failed) dir="$JOBQ_FAILED" ;;
    esac
    count=0
    for f in "$dir"/*.job; do
      [ -e "$f" ] || continue
      count=$((count + 1))
    done
    printf '%s %s\n' "$state" "$count"
  done
}
