# Modernize the nginx role

**Status:** Implemented in https://github.com/michaelrigart/ansible-role-nginx/pull/1
**Sign-off:** Michaël Rigart, 2026-12-24: "I follow your recommendations"
**Branch:** `feat/modernize`
**Size:** about 120 lines of non-test code, added plus deleted: the six role YAML files, one
template line and the workflow. It rests on a throwaway build of the role that ran on both systems.
Tests and the README come on top.

## Summary

- **Goal:** the role installs and configures nginx on Ubuntu 24.04 and Debian 13 with ansible-core
  2.21, keeping its variables and behaviour except where the current OS forces a change.
- **Done when:** it runs for real on both systems, syntax check and lint pass without deprecation
  warnings, and GitHub Actions proves all of that on every PR.
- **Your choices, as answered on 2026-12-24:** nginx comes from the distribution, with an optional
  extra repository; the two PPA variables stop the run with a message; the default TLS versions
  become 1.2 and 1.3; CI also runs the role on both systems.
- **One fix you have not seen yet:** with `nginx_service_state: stopped`, today's restart handler
  starts nginx again at the end of the run. It no longer does.
- **Needs nothing from you** between sign-off and the PR.

## Mandate

- **Goal.** The role installs and configures nginx on Ubuntu 24.04 and Debian 13 with ansible-core
  2.21, keeping its public variables and behaviour except for the changes this spec names.
- **Done when.**
  1. `tests/converge.sh` passes for `ubuntu:24.04` and `debian:13`, each with the distribution's
     nginx and with the nginx.org repository (the checks are under Tests).
  2. `ansible-playbook --syntax-check` and `ansible-lint --strict` pass, and neither they nor the
     real runs print an Ansible deprecation warning.
  3. `.github/workflows/ci.yml` runs all of the above on every PR, and is green on this one.
  4. The README lists every variable and every changed behaviour.
- **May touch.** This repository, on `feat/modernize` only; this line's own queue notes; local
  Docker images and containers named `nginx-role-*`. No other repository and no GitHub setting.
- **Increments.** One.
- **Dependencies.** For tests and CI only:
  [ansible-core 2.21.7](https://pypi.org/project/ansible-core/2.21.7/),
  [ansible-lint 26.11.1](https://pypi.org/project/ansible-lint/26.11.1/),
  [actions/checkout v7.0.1](https://github.com/actions/checkout/releases/tag/v7.0.1) pinned to
  commit `3d3c42e5aac5ba805825da76410c181273ba90b1`, the Docker images `ubuntu:24.04` and
  `debian:13`, in them the distribution's `systemd`, `systemd-sysv`, `python3-venv` and
  `ca-certificates`, and nginx from `https://nginx.org/packages/` with the key
  `https://nginx.org/keys/nginx_signing.key`. What these pull in themselves is included. On a
  server, only where `nginx_repository` is set: the distribution's `python3-debian`. No Ansible
  collection.
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. A lint rule objects to something that is public, such as a handler or variable name: I keep
     the name and exempt that one line from that one rule.
  2. A systemd container behaves differently on GitHub's runner than here: I adapt the test setup,
     not the role, and keep the same checks.
  3. A pinned version is withdrawn or broken: I take the nearest patch release of the same minor
     version and record it.
  4. GitHub Actions turns out to be disabled, or the token cannot open the PR: I park that step
     with its exact command and finish the rest.

## What is wrong today

- The role does not parse: `include` was removed from ansible-core.
- Behind that, two bugs fail every default run, and lint reports neither. The task reads
  `nginx_snippets` while the default is spelled `nginx_snippet`, and the template calls
  `iteritems()`, which Python 3 does not have.
- `ppa:nginx/stable` last published in 2020, has nothing for Ubuntu 24.04 and never served Debian.
- `apt_key` and `apt_repository` are deprecated in 2.21 and removed in 2.25. Debian 13 no longer
  has `apt-key`.
- `tests/test.yml` names the role as `../../ansible-role-nginx`, so from any other checkout, this
  one included, it tests a different copy.

## Design

### Package source

- By default the role installs `nginx_package` from the distribution: nginx 1.24 on Ubuntu 24.04
  and 1.26 on Debian 13. Both receive security updates, and both fit the default configuration
  (`www-data`, `sites-enabled`).
- `nginx_repository` (default `{}`) names one extra repository, with the keys `uris`, `suites`,
  `components` and `signed_by`. All four are required when it is set. They go unchanged to
  `ansible.builtin.deb822_repository`, which also installs `python3-debian`
  (`install_python_debian: true`).
- While `nginx_repository` is set, the package task refreshes the apt cache on every run instead of
  trusting one up to an hour old (decision 1 below). Otherwise a run could install the
  distribution's nginx.
- `state: present` stays: an nginx that is already installed is not replaced when a repository is
  added. The README says so.
- The role's first task stops the run when `nginx_ppa` or `nginx_ppa_key` is defined and names
  `nginx_repository` as the replacement. It is tagged `always`, so `--tags configuration` does not
  skip it.

### Public interface

| Name | Change |
|---|---|
| `nginx_ppa`, `nginx_ppa_key` | removed; setting one stops the run with a message |
| `nginx_repository` | new, `{}` |
| `nginx_snippets` | now has its default, `[]`; the misspelled `nginx_snippet` never did anything |
| `nginx_service_enabled` | default is the boolean `true` instead of the string `'yes'` |
| `nginx_config`, key `http` | `ssl_protocols TLSv1.2 TLSv1.3;`, nothing else |
| handler `nginx_restart` | same name; does nothing when `nginx_service_state` is `stopped` |
| tags `package`, `configuration`, `service` | unchanged |

The other variables keep their names, defaults and meaning.

### Tasks, handler, metadata

- `include` becomes `import_tasks`, which keeps the tags working on the tasks inside. Modules get
  their full names and modes are quoted.
- The snippets task keeps `with_items`. It is not deprecated and passes lint, and it also accepts a
  single path or a list of lists, which `loop` does not.
- The handler keeps the exact name `nginx_restart`, with that one line exempt from the lint rule on
  capitals. A `listen` alias would satisfy the rule, but a play that defines its own `nginx_restart`
  to replace the role's would then run both.
- The handler is skipped when `nginx_service_state` is `stopped`. Handlers run last, so it would
  otherwise undo the service task.
- `meta/main.yml`: `galaxy_tags` replaces `categories`, `min_ansible_version` is `'2.21'` (the
  version under test; `install_python_debian` itself needs 2.20), the platforms are Ubuntu `noble`
  and Debian `trixie`, and the description no longer mentions a PPA.

### Tests

- `tests/test.yml` applies the role as `{{ playbook_dir | dirname }}`, so it always tests the
  checkout it is in, whatever the folder is called. It then checks the result.
- `tests/converge.sh <image> [vars-file]` builds a small image with systemd and ansible-core, starts
  it as a privileged container and runs the playbook inside it. The same script runs locally and in
  CI. `tests/repository.yml` is the vars file for the nginx.org repository.
- For each system and source the script runs these steps on one fresh container:
  1. `nginx_ppa` alone, and `nginx_ppa_key` alone with `--tags configuration`, each fail with the
     message and change nothing;
  2. a run with the role's defaults succeeds (plus the vars file, for nginx.org), and a second one
     reports `changed=0`;
  3. nginx is active and enabled and answers 200 on port 80, `nginx -T` shows `TLSv1.2 TLSv1.3`,
     and the installed version comes from the expected source, for nginx.org also when the
     repository was already added but the apt cache does not know it yet;
  4. a run that adds a snippet, given as a single path, restarts nginx through the handler, and the
     snippet's own `server` answers on port 8080; the same snippet as a nested list gives
     `changed=0`;
  5. a run with a changed setting and `nginx_service_state: stopped` leaves nginx inactive;
  6. no output contains `[DEPRECATION WARNING]`.
- Each check is proved once by breaking what it guards and seeing it fail.

### CI

`.github/workflows/ci.yml` runs on `pull_request`, on `ubuntu-24.04`, with `contents: read` only.
Job `lint` runs the syntax check and lint in a virtual environment on the runner's own Python 3.12.
Job `converge` runs the script for the four combinations of system and source, in parallel. Actions
are pinned to a commit, Python packages to a version.

### README

It describes the new source, lists every variable, shows the nginx.org repository as an example,
names the supported systems and has a short "Upgrading" section with the interface table above. That
section also says that the role never removes a package source an earlier run added to a server.

## Rejected alternatives

- **nginx.org by default:** newer (1.30), but it puts a third-party key on every server, and its
  package has no `sites-enabled` or `snippets` directory.
- **Accepting the old PPA variables silently:** a server could get a different nginx unnoticed.
- **`apt_repository` with a hand-placed key:** deprecated, so it fails the second done-when.
- **A symlink `tests/roles/<name>` to the repository root:** `ansible-lint` follows it without end
  and crashes.
- **`loop` for the snippets:** it needs extra filters to accept what `with_items` accepts.
- **Molecule:** another dependency and its own configuration, for what one short script does.
- **Containers without systemd:** simpler, but they would test a service path servers do not use.

## Risks

- **Playbooks that relied on the PPA** stop at the first task until they are changed. That is
  intended, and the message says what to do.
- **A snippet in a directory the package does not have** fails on copy, as it does today. This
  matters for `snippets/…` with nginx.org's package; the README names it.
- **Dynamic modules:** the default configuration has never included `modules-enabled`, so modules
  from `nginx-extras` are installed but not loaded. Left as it is; you can add the `include` line
  through `nginx_config`.
- **Check mode on a fresh server** fails at the repository task when `nginx_repository` is set and
  `python3-debian` is not installed yet: the module cannot install it in check mode. The README
  names it.
- **CI depends on nginx.org and the distribution mirrors.** An outage there turns a PR red without a
  fault in the role; running the job again is the remedy.

## Decisions made without you

1. **When the apt cache is refreshed.** The signed design refreshed it only when the repository task
   changed something. If a first run adds the repository and then fails before the refresh, for
   example on a network error, the next run sees no change, trusts the old cache and installs the
   distribution's nginx, while reporting success. A test reproduced this on Debian 13.
   - *Options:* refresh on every run while `nginx_repository` is set; or keep the design and warn in
     the README.
   - *Taken:* refresh on every run. It costs one `apt update` per run on those servers, does not
     count as a change, and needs less code. Servers without `nginx_repository` still trust a cache
     up to an hour old.
   - *To reverse:* in `tasks/package.yml`, make `cache_valid_time` depend on the repository task's
     result again, and drop the test step named above.
