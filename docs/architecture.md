# Architecture

**English** · [Français](fr/architecture.md) · [Español](es/architecture.md) · [Italiano](it/architecture.md) · [Deutsch](de/architecture.md)

How ns8-backuppc works inside. For the daily use of the module, see the [admin guide](admin-guide.md).

## Overview

```mermaid
flowchart LR
    B[Browser] -- "https://host/" --> T["Traefik :443"]
    subgraph NS8["NS8 node, rootless module backuppc1"]
        T -- "http://127.0.0.1:TCP_PORT" --> P
        subgraph P["pod backuppc"]
            subgraph C["container backuppc-app"]
                I["init-backuppc<br/>oneshot"] --> H["httpd<br/>Apache :80"]
                I --> D["backuppc<br/>BackupPC daemon"]
            end
        end
        R[(Redis<br/>smarthost)] -. discover-smarthost .-> P
        A[(Account provider<br/>LDAP)] -. discover-ldap .-> P
    end
    D -- "rsync over SSH, SMB, rsyncd" --> X[Computers]
```

The module has one pod, `backuppc`, with one container, `backuppc-app`. The pod publishes port 80 on `127.0.0.1:TCP_PORT` only. Traefik is the only way in. `TCP_PORT` is given by NS8 (`org.nethserver.tcp-ports-demand=1`).

The pod uses `slirp4netns` with `allow_host_loopback`. It adds the name `accountprovider` for `10.0.2.2`, which is the node as seen from the pod.

## Images

Two images come from `build-images.sh`:

- `ghcr.io/stephdl/backuppc`: the module image. It holds `imageroot/` (actions, units, helpers) and the built UI.
- `ghcr.io/stephdl/backuppc-app`: the BackupPC container, built from `backuppc-app/Containerfile`.

The module image names the other one in its label `org.nethserver.images`. NS8 stores it as `BACKUPPC_APP_IMAGE` in the module environment.

The container image is built on Alpine 3.25. A build stage compiles BackupPC-XS 0.62 and rsync-bpc 3.1.3.3, and installs BackupPC 4.4.0 and `Net::FTP::AutoReconnect`. The final image has no compiler. It adds Apache with `mod_authnz_ldap`, `msmtp`, `rsync`, the OpenSSH client, `smbclient`, `par2`, `rrdtool` and `s6-overlay`.

Two patches are applied to BackupPC:

- `0001-data-dumper.patch`: the upstream fix for `Data::Dumper` in `configure.pl` and `config.pl` writing.
- `0002-cgi-permission.patch`: administrators and host owners match by exact name, without case. Upstream matched a substring.

Before it builds the module image, `build-images.sh` runs a smoke test on a fresh container. See [Testing](../README.md#testing).

## Container and s6 services

The container runs under s6-overlay (`/init`). It starts as root, to fix the volume owners and to start Apache. BackupPC and the Apache workers run as the user `backuppc` (uid and gid 1000).

Three s6 services:

- `init-backuppc` (oneshot): runs `backuppc-init`. It prepares everything, then writes `/run/backuppc-init.done`.
- `backuppc`: the BackupPC daemon, as `backuppc`. It waits for `init-backuppc`.
- `httpd`: Apache in the foreground. It waits for `init-backuppc` too.

If `init-backuppc` fails, the container stops (`S6_BEHAVIOUR_IF_STAGE2_FAILS=2`). There is no time limit on the wait (`S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0`).

What `backuppc-init` does, in order:

1. Creates the folders and fixes the owner of `conf`, `logs` and `home`. It does not walk the `data` pool.
2. Deletes a stale `config.ple` left by the old image.
3. Sets the time zone from `TZ`.
4. Creates `id_rsa` (4096 bit) and `id_ed25519` in `/home/backuppc/.ssh` if they are missing.
5. Runs `configure.pl` of BackupPC. At each start it upgrades `config.pl` in the `conf` volume when the version changed.
6. Runs `backuppc-set-admins`, which writes `$Conf{CgiAdminUsers}`.
7. Sets `$Conf{EMailAdminUserName}` from `ADMIN_EMAIL`, if it is not empty. With LDAP, sets `$Conf{EMailUserDestDomain}` to `@` and the domain, only if it was empty.
8. Writes `/etc/msmtprc` from the `SMTP_*` variables.
9. Writes the Apache auth include, `/etc/apache2/backuppc-auth.conf`: LDAP (`AuthLDAPURL` built from the `LDAP_*` variables) or a bcrypt `htpasswd` file for basic.

Apache serves BackupPC with `ScriptAlias /index.cgi` and `mod_cgi` in the prefork mode. Its logs go to stdout and stderr, so they land in the journal.

Helper scripts in the container:

- `backuppc-set-conf NAME VALUE [--if-equal CURRENT]`: sets a one line string in `config.pl`.
- `backuppc-set-admins`: computes the administrator list. It remembers the names it wrote in `/etc/backuppc/.managed-admins`, so it can tell a hand edit from its own names.

## Volumes

| Volume | In the container | Content | In the cluster backup |
|---|---|---|---|
| `data` | `/var/lib/backuppc` | The backup pool and the backups of every computer | only with `BACKUP_POOL` |
| `conf` | `/etc/backuppc` | `config.pl`, `hosts`, `pc/*.pl`, `.managed-admins` | yes |
| `home` | `/home/backuppc` | `.ssh`: keys and `known_hosts` of BackupPC | yes |
| `logs` | `/www/logs` | BackupPC logs | yes |

The list of saved volumes is `imageroot/etc/state-include.conf`. The module environment file is saved as well. `data` is in that list, so a restore always mounts the pool volume. `imageroot/etc/state-exclude.conf` keeps it out of the backup unless `BACKUP_POOL` is `True`. See [Cluster backup hooks](#cluster-backup-hooks).

## Environment variables

The module keeps its settings in `state/environment`. The main keys:

| Key | Set by | Meaning |
|---|---|---|
| `TRAEFIK_HOST` | configure-module | Host name of the web interface |
| `TRAEFIK_LETS_ENCRYPT` | configure-module | `True` or `False` |
| `TRAEFIK_HTTP2HTTPS` | configure-module | Always `True` |
| `LDAP_DOMAIN` | configure-module | The user domain, or `basic` |
| `AUTH_METHOD` | configure-module | `BASIC` or `LDAP` |
| `AUTH_USER` | configure-module | The basic user |
| `ADMIN_GROUP` | configure-module | Admin group. Read by `discover-ldap`, not passed to the container |
| `ADMIN_EMAIL` | configure-module | Address of the alerts |
| `BACKUP_POOL` | configure-module | `True` puts the `data` volume in the cluster backup. Missing means off. Not passed to the container |
| `BACKUPPC_APP_IMAGE` | NS8 | Image of the container |
| `TCP_PORT` | NS8 | Local port of Traefik's route |

The basic password is not in the environment, which the core copies to Redis. `configure-module` writes it to `state/secrets/auth.env` (`AUTH_PASS=...`, mode 0600, directory 0700). `state-include.conf` lists `state/secrets`, so the cluster backup holds it. Restore and clone bring the file back, then `configure-module` reads it.

Other files in `state/`, written by the helpers: `smarthost.env`, `discovery_ldap.env` and `timezone.env`.

The unit `backuppc-app.service` passes these variables to the container: `AUTH_METHOD`, `AUTH_USER`, `LDAP_*`, `SMTP_*`, `BPC_ADMIN_USERS`, `ADMIN_EMAIL` and `TZ`. `AUTH_PASS` comes from `--env-file=state/secrets/auth.env`. An `ExecStartPre` creates an empty file when it is missing, because podman fails on a missing env file.

The `LDAP_*` variables come from `discover-ldap`: `LDAP_HOST`, `LDAP_BIND_DN`, `LDAP_BIND_PW`, `LDAP_BASE_DN`, `LDAP_ATTRIBUTE` and `LDAP_SCOPE`. The `SMTP_*` variables come from `discover-smarthost`.

## Systemd units

All units run in the user session of the module (`systemctl --user`).

| Unit | Role |
|---|---|
| `backuppc.service` | Creates and starts the pod. `Requires` the app unit. |
| `backuppc-app.service` | Runs the container, with `podman run`. `BindsTo` the pod unit. |
| `backuppc-admins.service` | Oneshot. Runs `discover-ldap` then `refresh-admins`. Skips if the container is missing or its init is not done. |
| `backuppc-admins.timer` | Starts the unit above every hour (`OnCalendar=hourly`, `Persistent=true`). Enabled by `configure-module`. |

Before `backuppc-app.service` starts the container, it runs `discover-smarthost` (a failure is ignored), `discover-ldap` and `expand-configuration`. After the start it runs `wait-startup`, which waits up to 120 seconds for `/run/backuppc-init.done`. The unit has `TimeoutStartSec=300`. It adds the capability `NET_RAW`, so BackupPC can ping.

## Actions

| Action | What it does |
|---|---|
| `configure-module` | Checks that the host name is free in Traefik. Writes the environment. Binds the user domain. Sets the Traefik route (always with HTTPS redirect). Enables and restarts `backuppc.service`, enables the admin timer. |
| `get-configuration` | Returns the settings and the list of user domains. It never returns `auth_pass`. |
| `get-health` | Returns the usage of the disk that holds the `data` volume, default storage or an additional volume. `disk` holds `total`, `used`, `free`, `percent` and `mount`. `mount` is the mount point of the disk, like `/mnt/data`, only for a volume on an additional disk. It is `null` for the default storage. It is `null` when the volume cannot be read. `stopped_by_backup` is `true` while the cluster backup keeps BackupPC stopped. |
| `clone-module` | Runs `configure-module` with the settings of the source instance. |
| `restore-module` | Copies the settings from the saved environment, then runs `configure-module`. |
| `destroy-module` | Deletes the Traefik route. |

The input of `configure-module` is checked against `validate-input.json`. The answer of `get-configuration` against `validate-output.json`.

`update-module.d/` runs at each update:

- `05remove_old_image_env`: removes `DOCKER_BACKUPPC_IMAGE`.
- `07move_auth_pass`: moves `AUTH_PASS` from the environment to `state/secrets/auth.env`, then removes it from the environment. It writes the file first, so a failure never loses the password. A second run does nothing.
- `10force_https`: sets the Traefik route again, with the HTTPS redirect.
- `20restart`: restarts the services and enables the admin timer on old installs.

## Cluster backup hooks

The core runs `bin/module-dump-state` before the cluster backup, and `bin/module-cleanup-state` after a good one. The core holds the lock `state/.module-backup.lock` for the whole backup. It reads `state-exclude.conf` after `module-dump-state`.

`module-dump-state` writes `state-exclude.conf` again from `BACKUP_POOL`, at each backup. An update brings back the shipped file, which excludes `data`, and the next backup writes it again. With `BACKUP_POOL` off, it stops nothing. With it on and `backuppc-app.service` active, it:

1. writes the flag `$XDG_RUNTIME_DIR/backuppc-stopped-by-backup`. It is not in `state/`, which is saved,
2. starts a transient user unit with `systemd-run --user --collect`. The unit runs `flock` on the backup lock, then `module-cleanup-state`. The backup aborts if this unit does not start, and nothing is stopped,
3. stops `backuppc-app.service` and `backuppc.service`.

`module-cleanup-state` starts `backuppc.service` and `backuppc-app.service` if the flag exists, then removes the flag. The core does not run it when restic fails. The lock is released when the backup ends, good or not, so the transient unit then runs it. After a good backup the second run finds no flag and does nothing. If BackupPC was already stopped, no flag is written and the hooks do not start it.

## Events

- `user-domain-changed`: if the domain is the one of the module, restarts `backuppc.service`.
- `smarthost-changed`: restarts the module services, since the container reads `SMTP_*` only at its start.

## LDAP discovery

`bin/discover-ldap` asks the account provider for the user domain `LDAP_DOMAIN`. It writes `discovery_ldap.env` with the bind DN, the password, the base DN and the host. The host is always `ldap://10.0.2.2:PORT`, the account provider proxy of the node. The login attribute is `uid` for an OpenLDAP domain and `sAMAccountName` for Active Directory.

If the domain is not available, for example during a restore, it writes a fallback that points nowhere. The event `user-domain-changed` fixes it once the domain is back.

It also reads the members of `ADMIN_GROUP` and stores them in `BPC_ADMIN_USERS`. See [Administrators](admin-guide.md#administrators) for the rules. `refresh-admins` then runs `backuppc-set-admins` in the running container, with no restart.

## Smarthost discovery

`bin/discover-smarthost` reads the cluster smarthost settings from the local Redis replica. It writes `state/smarthost.env`: host, port, user, password, TLS mode and certificate check, and the node name for the mail domain. The container builds `/etc/msmtprc` from them. The sender is the smarthost user name when it contains `@`, else `backuppc@` and the node name.

See the [smarthost documentation](https://nethserver.github.io/ns8-core/core/smarthost/) of NS8.
