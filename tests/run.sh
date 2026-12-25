#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo 'usage: tests/run.sh <image>' >&2
  exit 1
fi

tag=nginx-role-$(printf '%s' "$1" | tr -c 'a-z0-9' '-')
name=$tag-$$

remove() {
  docker rm --force --volumes "$name" >/dev/null 2>&1 || true
}

docker build --quiet --tag "$tag" --build-arg "IMAGE=$1" tests
trap remove EXIT
trap 'exit 130' INT TERM

failed=0
for vars_file in '' tests/vars/repository.yml; do
  echo "=== $1, ${vars_file:-without extra variables}"
  docker run --detach --name "$name" --privileged --volume "$PWD:/role:ro" --workdir /role "$tag"
  docker exec "$name" tests/cases.sh "$vars_file" || failed=1
  remove
done
exit "$failed"
