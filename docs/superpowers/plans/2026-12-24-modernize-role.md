# Modernize the nginx role: implementation plan

**Status:** Implemented in https://github.com/michaelrigart/ansible-role-nginx/pull/1

**Goal:** the role installs and configures nginx on Ubuntu 24.04 and Debian 13 with ansible-core
2.21, proved by real runs in CI.

**Architecture:** the test harness comes first and fails against today's role. Then the role is
modernized for the distribution's nginx, then for the extra repository, then CI and the README.

**Tech stack:** ansible-core, ansible-lint, POSIX shell, Docker with systemd, GitHub Actions.

**Spec:** [`2026-12-24-modernize-role-design.md`](../specs/2026-12-24-modernize-role-design.md)

**Execution:** in the line's own session. The tasks are small and each builds on the one before.

## Global constraints

- ansible-core 2.21.7, ansible-lint 26.11.1, `actions/checkout` at
  `3d3c42e5aac5ba805825da76410c181273ba90b1` (v7.0.1). No collection, no other dependency.
- Public names, defaults and meanings stay, except for the spec's interface table.
- No output of a syntax check, lint or real run contains `[DEPRECATION WARNING]`.
- Docker images and containers are named `nginx-role-*`.
- Commits carry no tool attribution.

## Review focus

Inputs the spec does not list as a test case. Each is a step in `tests/checks.sh`.

1. An old variable set to an empty string: still refused. (Task 1)
2. `nginx_repository` with a key missing: the run fails, names the key and installs nothing. (Task 3)
3. `--check` on a server the role already configured: succeeds with `changed=0`. (Task 1)

## Files

| File | Holds |
|---|---|
| `tests/requirements.txt`, `tests/requirements-lint.txt` | the pinned versions; the second includes the first |
| `tests/Dockerfile` | build argument `IMAGE`; systemd, `python3-venv`, `ca-certificates`, ansible-core in `/opt/ansible` |
| `tests/converge.sh <image> [vars-file]` | host side: build, start, run the checks, always remove the container |
| `tests/checks.sh [vars-file]` | container side: the sequence of runs |
| `tests/lint.sh` | syntax check, strict lint and the deprecation check |
| `tests/test.yml` | applies the role, then checks the server's state |
| `tests/repository.yml` | `nginx_repository` for nginx.org |
| `tests/files/conf.d/test.conf` | the snippet: a `server` on port 8080 that returns 204 |

### Task 1: Test harness

**Files:** create the test files above except `repository.yml`; modify `tests/test.yml` and
`tests/inventory`.

**Depends on:** nothing.

**Interfaces, produced:** `tests/converge.sh <image> [vars-file]` and `tests/lint.sh` exit 0 only
when every check passes, and work from any directory. The vars file is a path from the repository
root.

- [ ] **Step 1: the inventory and the playbook.** The inventory line is `localhost
  ansible_connection=local ansible_python_interpreter=/usr/bin/python3`. `tests/test.yml` applies
  the role as `'{{ playbook_dir | dirname }}'`. Its `post_tasks` run after the handlers and are
  read-only, with `check_mode: false` where they run a command. They assert:
  - `nginx.service` is `enabled`, and `active`, or `inactive` when `nginx_service_state` is
    `stopped`;
  - `nginx -T` prints the line `ssl_protocols TLSv1.2 TLSv1.3;`;
  - unless stopped: port 80 answers 200, and port 8080 answers 204 when `nginx_snippets` is not
    empty.
- [ ] **Step 2: `tests/checks.sh`.** It waits up to 60 seconds for systemd, runs `apt-get update` so
  that the apt cache is fresh, prints the output of every run, and does this in order:
  1. `-e nginx_ppa=ppa:nginx/stable` fails, `-e nginx_ppa_key= --tags configuration` fails; both
     outputs contain `use nginx_repository instead` and `changed=0`, and there is no `nginx` command
     afterwards;
  2. a run with the defaults (and the vars file, here and below) succeeds;
  3. the same run again, and once more with `--check`, both report `changed=0`;
  4. `apt-cache madison nginx` lists the installed version from the expected host: `nginx.org` when a
     vars file is given, else `ubuntu.com` or `debian.org` by the image's `ID`; no match is a failure;
  5. `-e nginx_snippets=conf.d/test.conf` succeeds and changes nginx's main PID; the installed
     snippet is deleted, and a run with `-e '{"nginx_snippets": [["conf.d/test.conf"]]}'` puts it
     back; the same run again reports `changed=0`;
  6. after a line is added to `/etc/nginx/nginx.conf`, a run succeeds and changes nginx's main PID;
     after another, a run with `-e nginx_service_state=stopped` succeeds.

  Every run's output is searched for `[DEPRECATION WARNING]`.
- [ ] **Step 3: the other files.** The image gets a `/bin/kill` that calls the shell's own `kill` where
  it has none: nginx.org's unit stops nginx with it, and minimal Debian lacks it. The container is `--privileged`, mounts the repository read-only
  at `/role`, and its name ends in the script's process id, so several can run side by side.
- [ ] **Step 4: see it fail.** Run `tests/lint.sh` and `tests/converge.sh debian:13`.
  Expected: both fail on `ansible.builtin.include`, which was removed.
- [ ] **Step 5:** commit: "Test the role for real in containers".

### Task 2: The role on the distribution's nginx

**Files:** modify `defaults/main.yml`, `handlers/main.yml`, `meta/main.yml`, `tasks/main.yml`,
`tasks/package.yml`, `tasks/configuration.yml`, `templates/nginx.conf.j2`.

**Depends on:** Task 1.

- [ ] **Step 1: defaults.** Remove `nginx_ppa` and `nginx_ppa_key`. `nginx_service_enabled: true`,
  `nginx_snippets: []` (was `nginx_snippet`), `'ssl_protocols TLSv1.2 TLSv1.3;'`.
- [ ] **Step 2: tasks.** In `tasks/main.yml`, first an `assert` tagged `always` that both old
  variables are undefined, with `fail_msg: nginx_ppa and nginx_ppa_key were removed, use
  nginx_repository instead (see the README).`; then `import_tasks` for both files with their present
  tags; then the service task. In `tasks/package.yml` only the `apt` task stays. Full module names,
  names that start with a capital, `mode: '0644'`, booleans `true`. The snippets task keeps
  `with_items`.
- [ ] **Step 3: handler and template.** The handler keeps the name `nginx_restart` with
  `# noqa: name[casing]` on that line and gets `when: nginx_service_state != 'stopped'`. The template
  uses `items()`.
- [ ] **Step 4: metadata,** as the spec's Tasks section says.
- [ ] **Step 5:** `tests/lint.sh`, `tests/converge.sh ubuntu:24.04` and `tests/converge.sh debian:13`
  pass. Commit: "Bring the role up to date with ansible-core 2.21".

### Task 3: The extra repository

**Files:** modify `defaults/main.yml`, `tasks/package.yml`, `tests/checks.sh`; create
`tests/repository.yml`.

**Depends on:** Task 2.

- [ ] **Step 1: the test.** `tests/repository.yml` sets `uris` to
  `https://nginx.org/packages/<ubuntu|debian>` and `suites` to the release name, both from
  `ansible_facts`, `components: nginx` and `signed_by: https://nginx.org/keys/nginx_signing.key`.
  `tests/checks.sh` gets a run, next to the refused ones, with `nginx_repository` lacking only
  `suites`: it fails, its output contains `'suites'` in quotes, and there is no `nginx` command afterwards.
- [ ] **Step 2: see it fail.** `tests/converge.sh debian:13 tests/repository.yml` fails at that run:
  the role ignores the variable and succeeds.
- [ ] **Step 3: the role.** Add `nginx_repository: {}`. Before the `apt` task, a
  `deb822_repository` task named `nginx` with the four keys and `install_python_debian: true`, when
  `nginx_repository | length > 0`. The `apt` task's `cache_valid_time` is `0` under the same
  condition, else `3600` (the spec's decision 1). Its test, after the source of the version: nginx is
  purged, nginx.org's lists are deleted from `/var/lib/apt/lists`, and a run installs nginx from
  nginx.org again.
- [ ] **Step 4:** `tests/lint.sh` and all four `tests/converge.sh` combinations pass. Commit:
  "Support an extra package repository".

### Task 4: CI

**Files:** create `.github/workflows/ci.yml`.

**Depends on:** Task 1 (the two scripts), Task 3 (`tests/repository.yml`).

- [ ] **Step 1:** triggers on `pull_request` only, `permissions: contents: read`, runner
  `ubuntu-24.04`, checkout with `persist-credentials: false`, a timeout on both jobs. Job `lint`
  installs `tests/requirements-lint.txt` in a virtual environment and runs `tests/lint.sh`. Job
  `converge` has a matrix of the two images and `''` or `tests/repository.yml`, with
  `fail-fast: false`, and runs `tests/converge.sh`.
- [ ] **Step 2:** `tests/lint.sh` passes, which also lints the workflow's YAML. Commit: "Run the
  checks on every pull request".

### Task 5: README

**Files:** modify `README.md`.

**Depends on:** Task 3.

- [ ] **Step 1:** write what the spec's README section and Risks name for it: the source, the
  supported systems, every variable with its default, the nginx.org example, how to run the tests,
  and "Upgrading". Beside `nginx_repository` it says that an nginx that is already installed is not
  replaced when a repository is added.
- [ ] **Step 2:** every variable in `defaults/main.yml` is in the README, and the example equals
  `tests/repository.yml`. Commit: "Describe the modernized role".

### Task 6: Prove the checks

**Files:** none stay changed.

**Depends on:** Tasks 1 to 3.

- [ ] **Step 1:** make one copy of the repository per change below, under `.superpowers/mutants/` in
  the checkout (never tracked), and see the named check fail in each, for the named reason. Record
  the results for the PR, then remove the copies.

| Change | Fails at |
|---|---|
| the assert without `tags: always` | the refused `nginx_ppa_key` |
| the assert without `nginx_ppa` | the refused `nginx_ppa` |
| the assert moved to the end of `tasks/main.yml` | `changed=0` of a refused run |
| the default spelled `nginx_snippet` again | the run with the defaults |
| the old `ssl_protocols` line | the TLS assertion |
| the `ssl_protocols` line commented out | the TLS assertion |
| `nginx_service_enabled: false` | the enabled assertion |
| the `sites-enabled` include gone | port 80, without a vars file |
| an added task that always changes | `changed=0` of the second run |
| an added task that changes only in check mode | `changed=0` of the `--check` run |
| nginx.org as the default `nginx_repository` | the source of the version, without a vars file |
| a fixed `cache_valid_time: 3600` | the source after the lists were deleted |
| the cache refreshed only when the repository task changed | the source after the lists were deleted |
| the repository task skipped when a key is missing | the incomplete `nginx_repository` |
| `loop` instead of `with_items` | the single path |
| nested lists filtered out of `with_items` | the snippet put back |
| `notify` gone from the snippets task | port 8080 |
| `notify` gone from the `nginx.conf` task | the main PID after a changed configuration |
| `suites` made optional | the incomplete `nginx_repository` |
| the handler reloads instead of restarting | the main PID |
| the handler without its `when` | the stopped run |
| the image without `/bin/kill`, with nginx.org | the stopped run |
| an added `apt_repository` task | the deprecation check |
| `mode: 0644` without quotes | `tests/lint.sh` |

### Task 7: The pull request

**Files:** the status lines of the spec and this plan.

**Depends on:** Tasks 1 to 6 and the final branch review, with its fixes committed.

- [ ] **Step 1:** the pre-merge review approves the branch. Push `feat/modernize` by name and open the
  PR against `master`. If the token cannot open it, park that with its exact command, as the mandate
  says; both statuses then stay `In progress`.
- [ ] **Step 2:** set both statuses to `Implemented`, citing the PR's URL, and commit. This is the
  final commit.
- [ ] **Step 3:** on the final commit, `tests/lint.sh` and all four `tests/converge.sh` combinations
  pass and the pre-merge review approves. Push it.
- [ ] **Step 4:** on the PR's last commit, see job `lint` and all four `converge` jobs run and turn
  green. A fix made here is a new final commit: repeat step 3 and look again. If Actions is
  disabled, park enabling it.
