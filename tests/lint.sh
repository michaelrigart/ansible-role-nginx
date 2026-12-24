#!/bin/sh
set -eu

cd -- "$(dirname -- "$0")/.."
log=$(mktemp "${TMPDIR:-/tmp}/nginx-role.XXXXXX")
trap 'rm -f "$log"' EXIT

check() {
  echo "== $*"
  status=0
  "$@" >"$log" 2>&1 || status=$?
  cat "$log"
  [ "$status" -eq 0 ] || exit "$status"
  if grep -qF '[DEPRECATION WARNING]' "$log"; then
    echo 'FAILED: a deprecation warning' >&2
    exit 1
  fi
}

check ansible-playbook -i tests/inventory --syntax-check tests/test.yml
check ansible-lint --strict --offline
