#!/bin/sh
set -eu

vars_file=${1:-}
PATH=/opt/ansible/bin:$PATH
export PATH
log=$(mktemp)

fail() {
  echo "FAILED: $1" >&2
  exit 1
}

play() {
  title=$1
  shift
  echo "== $title"
  status=0
  ansible-playbook -i tests/inventory tests/test.yml ${vars_file:+-e "@$vars_file"} "$@" \
    >"$log" 2>&1 || status=$?
  cat "$log"
  if grep -qF '[DEPRECATION WARNING]' "$log"; then
    fail "$title: a deprecation warning"
  fi
}

succeeds() {
  play "$@"
  [ "$status" -eq 0 ] || fail "$title: the run failed"
}

changes_nothing() {
  succeeds "$@"
  grep -q 'changed=0 ' "$log" || fail "$title: something changed"
}

refuses() {
  text=$1
  shift
  play "$@"
  [ "$status" -ne 0 ] || fail "$title: the run succeeded"
  grep -qF "$text" "$log" || fail "$title: the message lacks '$text'"
  grep -q 'changed=0 ' "$log" || fail "$title: something changed"
  if command -v nginx; then
    fail "$title: nginx is installed"
  fi
}

comes_from() {
  version=$(dpkg-query --show --showformat='${Version}' nginx)
  apt-cache madison nginx | grep -F " $version " | grep -F "$1" \
    || fail "$title: nginx $version does not come from $1"
}

main_pid() {
  systemctl show --property MainPID --value nginx
}

timeout 60 sh -c '
  until systemctl is-system-running --wait 2>/dev/null | grep -Eq "running|degraded"; do
    sleep 1
  done
' || fail 'systemd did not start'
apt-get update

refuses 'use nginx_repository instead' 'nginx_ppa' -e nginx_ppa=ppa:nginx/stable
refuses 'use nginx_repository instead' 'empty nginx_ppa_key, configuration only' \
  -e nginx_ppa_key= --tags configuration
refuses "'suites'" 'incomplete nginx_repository' \
  -e '{"nginx_repository": {"uris": "u", "components": "c", "signed_by": "s"}}'

succeeds 'defaults'
changes_nothing 'defaults, second run'
changes_nothing 'defaults, check mode' --check

# shellcheck source=/dev/null
. /etc/os-release
if [ -n "$vars_file" ]; then
  comes_from nginx.org
  apt-get purge --yes nginx
  rm /var/lib/apt/lists/nginx.org_*
  succeeds 'repository already added, but unknown to the apt cache'
  comes_from nginx.org
elif [ "$ID" = ubuntu ]; then
  comes_from ubuntu.com
else
  comes_from debian.org
fi

pid=$(main_pid)
succeeds 'snippet as a single path' -e nginx_snippets=conf.d/test.conf
[ "$(main_pid)" != "$pid" ] || fail "$title: nginx was not restarted"
rm /etc/nginx/conf.d/test.conf
succeeds 'snippet in a nested list' -e '{"nginx_snippets": [["conf.d/test.conf"]]}'
[ -f /etc/nginx/conf.d/test.conf ] || fail 'the snippet was not put back'
changes_nothing 'snippet in a nested list, second run' \
  -e '{"nginx_snippets": [["conf.d/test.conf"]]}'

echo '# changed by hand' >>/etc/nginx/nginx.conf
pid=$(main_pid)
succeeds 'changed configuration'
[ "$(main_pid)" != "$pid" ] || fail "$title: nginx was not restarted"

echo '# changed by hand' >>/etc/nginx/nginx.conf
succeeds 'stopped, with a changed configuration' -e nginx_service_state=stopped

echo 'All checks passed.'
