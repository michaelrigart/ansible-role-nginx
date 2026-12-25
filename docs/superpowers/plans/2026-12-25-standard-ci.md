# Standard CI for the nginx role

**Goal:** the nginx role runs the standard CI of the aliases role and is ready to publish from a tag.

**Architecture:** `ci.yml` calls only `tests/lint.sh` and `tests/run.sh <image>`. `run.sh` calls
`converge.sh`, which stays as it was, once for each of the role's two scenarios. That script builds the
systemd image and runs `cases.sh` in a new container.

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
- Today's lint has no profile, so it runs every default rule. The shared `.ansible-lint` sets the profile
  `production`, which leaves out `args`, `complexity`, `event-query`, `loop-var-prefix` and `run-once`.
  That file has to be the same in all roles, so `run.sh` also runs today's command, without a settings
  file, and fails on a deprecation warning in its output, as today. This is
  [decision 2 of the spec](https://github.com/michaelrigart/ansible-role-aliases/blob/d231b8c/docs/superpowers/specs/2026-12-25-standard-ci-design.md#decisions-made-without-you).
- The test image installs only ansible-core, with `tests/requirements.txt` as the constraints file, now
  that this file also pins ansible-lint and cryptography.

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh`, `.ansible-lint` and `tests/requirements.txt` equal those of
  `origin/feat/standard-ci` in aliases (its `main` once merged) byte for byte, file modes included.
- `tasks`, `handlers`, `templates` and `defaults` do not change. If a test shows that the role is at
  fault, it is parked with the cause.
- Docker images and containers are named `nginx-role-*`.
- The role tests run on GitHub only, decided by Michael on 2026-12-25 during the build. What was already
  shown in local containers by then is named in its step.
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

**Files:** create `tests/run.sh`; modify `tests/converge.sh`; rename `tests/checks.sh` to `tests/cases.sh`

**Interfaces:** produces `tests/run.sh <image>`, which always lints and runs both scenarios, and exits 0
only when all of that passes. An interrupt stops it. Without an image it prints
`usage: tests/run.sh <image>` and fails.

- [x] **Step 1:** Rename `checks.sh`, byte for byte. In `converge.sh <image> [vars-file]` only that name
  and the shell change (`bash`, like the other scripts on the host).
- [x] **Step 2:** `run.sh` runs `converge.sh` without a vars file and with `tests/vars/repository.yml`, then
  `ansible-lint --strict --offline --config-file /dev/null` with `ANSIBLE_DEPRECATION_WARNINGS=true`. The
  pattern of `lint.sh` in its output is a failure. The script remembers a failure and goes on, as the
  independent jobs of today do.
- [x] **Step 3:** With a stand-in for `docker` that fails or hangs on a chosen call: a failed build, start,
  check or removal in one scenario does not stop the other, and the exit is non-zero. An interrupt in
  either scenario gives 130, starts nothing more and leaves no container. A failed lint and a deprecation
  warning in its output give a non-zero exit too.
- [x] **Step 4:** With a mistyped module parameter in `tasks/package.yml`, or `strategy: free` in
  `tests/test.yml`, `lint.sh` passes and `run.sh` fails. On the unchanged role both pass.
- [x] **Step 5:** In local containers on `debian:13`, with an earlier form of `run.sh`: with the origin
  check for nginx.org broken, the first scenario ended with `All checks passed.` and `run.sh` exited 1.
  Without an argument: usage, non-zero. `shellcheck` passes on all scripts.
- [x] **Step 6:** Commit: `Run both scenarios from one test script`

## Task 3: Workflow, metadata and README

**Depends on:** Tasks 1 and 2 (the workflow calls both scripts)

**Files:** modify `.github/workflows/ci.yml`, `meta/main.yml`, `README.md`

- [x] **Step 1:** Copy `ci.yml` from aliases.
- [x] **Step 2:** Add `namespace: michaelrigart` as the first key of `galaxy_info`. In the README, use
  `michaelrigart.nginx` in the example and describe `tests/lint.sh` and `tests/run.sh <image>`.
- [x] **Step 3:** Galaxy's importer 0.4.45, in scratch, loads the role without an error or a lint warning,
  with the namespace `michaelrigart` in its metadata. Galaxy's server takes the name `nginx` from the
  repository's name. No tracked file outside `docs` names `MichaelRigart.`, `checks.sh` or
  `requirements-lint.txt`.
- [x] **Step 4:** `tests/lint.sh` passes, and the four shared files have the same git ids and modes as in
  aliases.
- [x] **Step 5:** Commit: `Run the standard CI and publish from a version tag`

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3, the final review and the pre-merge approval

- [ ] **Step 1:** Open the pull request with the table below and a link to the spec. `lint`, both `role`
  jobs and `ci` are green, with `All checks passed.` twice in each `role` job; `publish` is skipped.
- [ ] **Step 2:** Push one commit that breaks the origin check for the distribution in `cases.sh`. Both
  `role` jobs and `ci` turn red, and the second scenario still ends with `All checks passed.` Then put the
  branch back on the reviewed head with a lease, and wait for green.
- [ ] **Step 3:** It stays on hold until the `publish` job of the aliases tag `v1.0.0` is green and the
  shared files still equal those on the `main` of aliases.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint --strict --offline`, every default rule | both `role` jobs, the same command in `tests/run.sh`; `tests/lint.sh` runs the rules of the profile `production` |
| No deprecation warning in either | the same |
| `ubuntu:24.04` with the distribution's nginx | the `ubuntu:24.04` job, first scenario |
| `ubuntu:24.04` with nginx.org | the `ubuntu:24.04` job, second scenario |
| `debian:13` with the distribution's nginx | the `debian:13` job, first scenario |
| `debian:13` with nginx.org | the `debian:13` job, second scenario |
| Every check in `tests/checks.sh` | `tests/cases.sh`, unchanged |
| On pull requests | the same, and on pushes to `main` and version tags |
| Python of the runner for the lint job | Python 3.13 |
