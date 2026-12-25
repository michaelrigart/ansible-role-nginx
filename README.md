Ansible Nginx Role
==================

An ansible role for installing and configuring Nginx.

Nginx comes from the distribution's own packages, or from another package repository when you set
`nginx_repository`.

Requirements
------------

- ansible-core 2.21 or later
- Ubuntu 24.04 (noble) or Debian 13 (trixie) on the server

Check mode needs a server on which nginx is installed. On a new one `--check` fails, because it does
not install the package that the later tasks need.

Role Variables
--------------

| Variable | Default | Meaning |
|---|---|---|
| `nginx_repository` | `{}` | an extra package repository to install nginx from, see below |
| `nginx_package` | `nginx` | name of the nginx package you want to install |
| `nginx_path` | `/etc/nginx` | path of the nginx configuration |
| `nginx_service_state` | `started` | state for the nginx service |
| `nginx_service_enabled` | `true` | indicates if you want the nginx service enabled |
| `nginx_snippets` | `[]` | extra files to copy, see below |
| `nginx_config` | see `defaults/main.yml` | dictionary that holds the nginx configuration |

### nginx_repository

All four keys are required. This installs the stable version from nginx.org:

```yaml
nginx_repository:
  uris: 'https://nginx.org/packages/{{ ansible_facts.distribution | lower }}'
  suites: '{{ ansible_facts.distribution_release }}'
  components: nginx
  signed_by: https://nginx.org/keys/nginx_signing.key
```

- First remove any other entry for the same repository from `/etc/apt/sources.list.d/`. Two entries
  with different keys, or on Ubuntu one with and one without a key, make every apt command fail.
- An nginx that is already installed is not replaced when you add a repository.
- Every run refreshes the apt cache while a repository is set.
- The role installs `python3-debian` on the server, which Ansible needs to manage the repository.
  Check mode cannot do that, so `--check` fails on a server that does not have it yet.
- The nginx.org package has no `sites-enabled` and no `snippets` directory. It serves what is in
  `conf.d`.
- The nginx.org service needs `/bin/kill` to stop cleanly. A minimal Debian without it needs the
  package `procps`; a normal installation has it.

### nginx_snippets

Each entry is a path, both under the `files` directory of your playbook and under `nginx_path` on
the server. The directory must already exist on the server.

```yaml
nginx_snippets:
  - snippets/ssl.conf
```

### nginx_config

The entries under `main` go at the top of `nginx.conf`. Every other key becomes a block of that name.
Setting the variable replaces the whole default, so start from the one in `defaults/main.yml`.

The default does not load the dynamic modules that Debian and Ubuntu package separately, such as
those of `nginx-extras`. To load them, add `include /etc/nginx/modules-enabled/*.conf;` to `main`.

Example Playbook
----------------

```yaml
- hosts: servers
  roles:
     - { role: michaelrigart.nginx, become: true }
```

Upgrading
---------

The version for ansible-core 2.21 changes the following:

| Name | Change |
|---|---|
| `nginx_ppa`, `nginx_ppa_key` | removed; the role stops with a message when one is set |
| `nginx_repository` | new; replaces the two above |
| source of nginx | the distribution's package instead of `ppa:nginx/stable`, which has no packages for Ubuntu 24.04 |
| `nginx_snippets` | now has a default; the default used to be misspelled as `nginx_snippet` |
| `nginx_service_enabled` | the default is the boolean `true` instead of the string `'yes'`; same effect |
| `nginx_config` | the default allows TLS 1.2 and 1.3 instead of 1.0, 1.1 and 1.2 |
| `nginx_service_state: stopped` | nginx stays stopped; a changed configuration used to start it again |
| handler `nginx_restart` | does nothing while `nginx_service_state` is `stopped`, also when your own tasks notify it |

The role never removes a package source that an earlier run added to a server. If that source was
nginx.org, delete its file, such as `/etc/apt/sources.list.d/nginx_org_packages_ubuntu.list`, before
you set `nginx_repository` for nginx.org.

Tests
-----

Both scripts need the packages in `tests/requirements.txt`.

`tests/lint.sh` checks the syntax and lints the role with the settings that all roles share.

`tests/run.sh <image>` runs the role in privileged Docker containers with systemd and checks the
result, first with the distribution's nginx and then with the one from nginx.org. Then it lints the role
with every default rule:

```sh
tests/run.sh ubuntu:24.04
tests/run.sh debian:13
```

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
