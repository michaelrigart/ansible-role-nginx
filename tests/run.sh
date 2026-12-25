#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo 'usage: tests/run.sh <image>' >&2
  exit 1
fi

lint_every_rule() {
  local output status=0
  output=$(ansible-lint --strict --offline --config-file /dev/null 2>&1) || status=$?
  echo "$output"
  [ "$status" -eq 0 ] && ! grep -F '[DEPRECATION WARNING]' <<<"$output"
}

trap 'exit 130' INT TERM

failed=0
lint_every_rule || failed=1
for vars_file in '' tests/vars/repository.yml; do
  echo "=== $1, ${vars_file:-without extra variables}"
  tests/converge.sh "$1" "$vars_file" || failed=1
done
exit "$failed"
