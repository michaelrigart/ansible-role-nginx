#!/usr/bin/env bash
set -eu

image=$1
vars_file=${2:-}
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tag=nginx-role-$(printf '%s' "$image" | tr -c 'a-z0-9' '-')
name=$tag-$$

docker build --quiet --tag "$tag" --build-arg "IMAGE=$image" "$root/tests"
trap 'docker rm --force --volumes "$name" >/dev/null' EXIT
trap 'exit 130' INT TERM
docker run --detach --name "$name" --privileged --volume "$root:/role:ro" --workdir /role "$tag"
docker exec "$name" tests/cases.sh "$vars_file"
