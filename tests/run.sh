#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
  echo 'usage: tests/run.sh <image>' >&2
  exit 1
fi

image=$1
tag=nginx-role-$(printf '%s' "$image" | tr -c 'a-z0-9' '-')
name=$tag-$$

scenario() {
  docker run --detach --name "$name" --privileged --volume "$PWD:/role:ro" --workdir /role "$tag" &&
    docker exec "$name" tests/cases.sh "$1"
}

failed=0
ansible-lint --strict --offline --config-file /dev/null || failed=1

docker build --quiet --tag "$tag" --build-arg "IMAGE=$image" tests
trap 'docker rm --force --volumes "$name" >/dev/null' EXIT
trap 'exit 130' INT TERM

for vars_file in '' tests/vars/repository.yml; do
  echo "=== $image, ${vars_file:-without extra variables}"
  scenario "$vars_file" || failed=1
  docker rm --force --volumes "$name" >/dev/null || failed=1
done
trap - EXIT
exit "$failed"
