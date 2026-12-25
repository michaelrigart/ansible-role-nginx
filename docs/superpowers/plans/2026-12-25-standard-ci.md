# Standard CI for the nginx role

**Goal:** the nginx role runs the standard CI of the aliases role and is ready to publish from a tag.

**Architecture:** `ci.yml` calls only `tests/lint.sh` and `tests/run.sh <image>`. `run.sh` builds the
systemd image and runs `cases.sh` in a new container for each of the role's two scenarios.

**Spec:** [One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md),
step 4, signed in `609a894`

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 4 runs on that pull request

**Execution:** in the line's own session. The tasks are small and each builds on the one before.

## Special here

- Today's workflow has four jobs: two images, each with the distribution's nginx and with nginx.org. The
  standard workflow passes only the image, so `run.sh` runs both scenarios, each in a new container:
  `cases.sh` starts by checking that a refused run leaves nginx uninstalled. Today no failed job stops
  another, so the second scenario also runs when the first one fails.
- `tests/repository.yml` holds variables, not a playbook, so it moves to `tests/vars/`.
- The test image installs only ansible-core, with `tests/requirements.txt` as the constraints file, now
  that this file also pins ansible-lint and cryptography.

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh`, `.ansible-lint` and `tests/requirements.txt` equal those of
  `origin/feat/standard-ci` in aliases (its `main` once merged) byte for byte, file modes included.
- `tasks`, `handlers`, `templates` and `defaults` do not change. If a test shows that the role is at
  fault, it is parked with the cause.
- Docker images and containers are named `nginx-role-*`; one test container runs at a time.
- Nothing in this plan pushes a tag.

## Review focus

1. A check that fails only in the nginx.org scenario: `run.sh` exits non-zero. (Task 2)
2. A check that fails only in the first scenario: the second one still runs to its end, and `run.sh`
   exits non-zero. (Task 2)
3. A failed or interrupted run leaves no container behind. (Task 2)

## Task 1: The shared lint files

**Depends on:** nothing

**Files:** modify `tests/lint.sh`, `tests/requirements.txt`, `tests/Dockerfile`; create `.ansible-lint`;
delete `tests/requirements-lint.txt`; move `tests/repository.yml` to `tests/vars/repository.yml`. The
workflow still names the old paths until Task 3 replaces it; only the finished branch is pushed.

- [x] **Step 1:** Copy `tests/lint.sh`, `.ansible-lint` and `tests/requirements.txt` from aliases. With
  `repository.yml` still in place `tests/lint.sh` fails, because that file is not a playbook.
- [x] **Step 2:** Move `repository.yml` and delete `requirements-lint.txt`. In the `Dockerfile`, install
  `--constraint /tmp/requirements.txt ansible-core`.
- [x] **Step 3:** `tests/lint.sh` passes with profile `production`. With a task without a name it fails.
- [x] **Step 4:** Commit: `Lint with the shared settings`

## Task 2: One entry point for the tests

**Depends on:** Task 1 (`tests/vars/repository.yml`, the `Dockerfile`)

**Files:** rename `tests/converge.sh` to `tests/run.sh` and `tests/checks.sh` to `tests/cases.sh`

**Interfaces:** produces `tests/run.sh <image>`, which always runs both scenarios and exits 0 only when
every check passes in both. An interrupt stops it at once. Without an image it prints `usage: tests/run.sh <image>` and fails.

- [x] **Step 1:** Rename both. `cases.sh [vars-file]` keeps its content byte for byte.
- [x] **Step 2:** `run.sh` builds the image once. For no vars file and then for `tests/vars/repository.yml`
  it starts a container, runs `cases.sh` in it, remembers a failure and removes the container. A trap
  removes it when the script is interrupted or ends early.
- [x] **Step 3:** `tests/run.sh ubuntu:24.04` and `tests/run.sh debian:13`: `All checks passed.` twice each,
  exit 0. The container has ansible-core 2.21.7 and no ansible-lint.
- [x] **Step 4:** Break the origin check for nginx.org in `cases.sh`: the first scenario passes and `run.sh`
  exits non-zero. Break the one for the distribution instead: the first scenario fails, the second still
  ends with `All checks passed.`, and `run.sh` exits non-zero. Restore. Without an argument: usage,
  non-zero.
- [x] **Step 5:** Send an interrupt to `run.sh` and its children while `cases.sh` runs, once in each
  scenario: it exits 130 and starts nothing more. After every run of steps 3 to 5, no container of that
  run is left.
- [x] **Step 6:** Commit: `Run both scenarios from one test script`

## Task 3: Workflow, metadata and README

**Depends on:** Tasks 1 and 2 (the workflow calls both scripts)

**Files:** modify `.github/workflows/ci.yml`, `meta/main.yml`, `README.md`

- [x] **Step 1:** Copy `ci.yml` from aliases.
- [x] **Step 2:** Add `namespace: michaelrigart` as the first key of `galaxy_info`. In the README, use
  `michaelrigart.nginx` in the example and describe `tests/lint.sh` and `tests/run.sh <image>`.
- [x] **Step 3:** Galaxy's importer 0.4.45, in scratch, loads the role without an error or a lint warning,
  with the namespace `michaelrigart` in its metadata. Galaxy's server takes the name `nginx` from the
  repository's name. No tracked file outside `docs` names `MichaelRigart.`, `converge.sh`,
  `checks.sh` or `requirements-lint.txt`.
- [x] **Step 4:** `tests/lint.sh` passes, and the four shared files have the same git ids and modes as in
  aliases.
- [x] **Step 5:** Commit: `Run the standard CI and publish from a version tag`

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3, the final review and the pre-merge approval

- [ ] **Step 1:** Open the pull request with the table below and a link to the spec. `lint`, both `role`
  jobs and `ci` are green; `publish` is skipped.
- [ ] **Step 2:** It stays on hold until the `publish` job of the aliases tag `v1.0.0` is green and the
  shared files still equal those on the `main` of aliases.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint --strict --offline` | the same through `.ansible-lint`, with the profile `production` |
| No deprecation warning in either | the same |
| `ubuntu:24.04` with the distribution's nginx | the `ubuntu:24.04` job, first scenario |
| `ubuntu:24.04` with nginx.org | the `ubuntu:24.04` job, second scenario |
| `debian:13` with the distribution's nginx | the `debian:13` job, first scenario |
| `debian:13` with nginx.org | the `debian:13` job, second scenario |
| Every check in `tests/checks.sh` | `tests/cases.sh`, unchanged |
| On pull requests | the same, and on pushes to `main` and version tags |
| Python of the runner for the lint job | Python 3.13 |
