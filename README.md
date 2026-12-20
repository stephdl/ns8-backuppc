# ns8-backuppc

## Install

Instantiate the module with:

    add-module ghcr.io/stephdl/backuppc:latest 1

The output of the command will return the instance name.
Output example:

    {"module_id": "backuppc1", "image_name": "backuppc", "image_url": "ghcr.io/stephdl/backuppc:latest"}

## Configure

Let's assume that the mattermost instance is named `backuppc1`.

Launch `configure-module`, by setting the following parameters:
- `host`: a fully qualified domain name for the application
- `lets_encrypt`: enable or disable Let's Encrypt certificate (true/false)
- `ldap_domain`: basic for no LDAP authentication or set a valid LDAP domain
- `auth_pass`: password for basic authentication
- `auth_user`: user for basic authentication
- `admin_group`: optional, a group of the user domain whose members are
  BackupPC administrators. A new install gets `domain admins`. An empty value
  keeps the legacy administrators, `backuppc administrator`
- `admin_email`: optional, the address that receives the BackupPC alerts. An
  empty value leaves `$Conf{EMailAdminUserName}` as it is

HTTP requests are always redirected to HTTPS. The old `http2https` key is
still accepted and ignored.

For API callers: `auth_user` and `auth_pass` are required in LDAP mode too.
Send empty strings when they are not used. Basic mode is
`"ldap_domain": "basic"`.

Example:

```
api-cli run configure-module --agent module/backuppc1 --data - <<EOF
{
    "host": "backuppc.domain.org",
    "lets_encrypt": true,
    "ldap_domain": "domain.org",
    "auth_pass": "password",
    "auth_user": "user",
    "admin_group": "domain admins",
    "admin_email": "admin@domain.org"
}
EOF
```

The above command will:
- start and configure the backuppc instance
- configure a virtual host for trafik to access the instance

## Get the configuration
You can retrieve the configuration with

```
api-cli run get-configuration --agent module/backuppc1
```

## Container image

The BackupPC image, `ghcr.io/stephdl/backuppc-app`, is built in this
repository from `backuppc-app/`. `build-images.sh` builds it, runs a smoke
test with podman, then builds the module image. A failed check stops the
build, so a broken image is never pushed. The container runs BackupPC and
Apache under s6-overlay, and follows the node timezone. Apache logs go to
journald.

The module passes these variables to the container: `AUTH_METHOD`,
`AUTH_USER`, `AUTH_PASS`, `LDAP_HOST`, `LDAP_BIND_DN`, `LDAP_BIND_PW`,
`LDAP_BASE_DN`, `LDAP_ATTRIBUTE`, `LDAP_SCOPE`, `LDAP_DOMAIN`,
`BPC_ADMIN_USERS`, `ADMIN_EMAIL`, `TZ` and `SMTP_*`.

## Update

At its first start, the new image runs `configure.pl`, which rewrites
`config.pl` in the `conf` volume. There is no way back, so back up the
`conf` volume before the update, for example with a cluster backup of the
module.

## Backup

Only the volumes/logs, volumes/conf, and volumes/home directories are included in the NetheServer backup. The volumes/data directory is excluded to prevent the restic backup size from increasing excessively.

## Administrator of the CGI user interface

The module writes `$Conf{CgiAdminUsers}` at each start, so do not edit it
in the BackupPC UI. The list depends on the authentication:

- LDAP with `admin_group` set: the members of that group. If the group does
  not exist or is empty, only `backuppc`
- LDAP without `admin_group`: `backuppc administrator`, as in older releases
- basic: `backuppc` and `auth_user`

Group members are read again when the service starts and every hour by the
`backuppc-admins.timer` unit. To apply a change at once:

    runagent -m backuppc1 systemctl --user start backuppc-admins.service

Names are compared without case, and only whole names in the list match.
Other users see only the hosts where they are `user` or in `moreUsers` in
the hosts list.

## test email

Once the mail notification is configured in the cluster, the BackupPC module can send emails. You can test this by sending an email using the command line.

Before testing, ensure the EMailFromUserName setting (found in the BackupPC UI) is correctly set to your email address.

```
runagent -m backuppc1 podman exec backuppc-app su -s /bin/sh backuppc -c '/usr/local/BackupPC/bin/BackupPC_sendEmail -u foo@domain.com'
```

## copy the backuppc rsa key to a linux host

In order to use the rsync server to backup a linux host, yo have to send the rsa keys of backuppc to the remote host, this will allow to identify without password
As a side note, to be able to restore the file and copy without ownership issue, the root user is needed.

```
runagent -m backuppc1  podman exec -ti backuppc-app su -s /bin/sh backuppc
ssh-copy-id -i ~backuppc/.ssh/id_rsa.pub  root@192.168.1.10
```

## rsyncd on your windows client

Download and run cygwin-rsyncd-3.2.3.0_installer.exe to install rsyncd on your WinXX client for doing BackupPC backups.

See the customized version in the BackupPC repository : https://github.com/backuppc/cygwin-rsyncd

Or you can either install the version from cygwin : https://www.cygwin.com/

## login to the container

`runagent -m backuppc1  podman exec -ti backuppc-app bash`

## become the user agent

`runagent -m backuppc1`

## Uninstall

To uninstall the instance:

    remove-module --no-preserve backuppc1

# LDAP discovering

the module can achieve alone to auto discovery the available LDAP provider, it is a mandatory for the self service restoration

## Smarthost setting discovery

Some configuration settings, like the smarthost setup, are not part of the
`configure-module` action input: they are discovered by looking at some
Redis keys.  To ensure the module is always up-to-date with the
centralized [smarthost
setup](https://nethserver.github.io/ns8-core/core/smarthost/) every time
backuppc starts, the command `bin/discover-smarthost` runs and refreshes
the `state/smarthost.env` file with fresh values from Redis.

Furthermore if smarthost setup is changed when backuppc is already
running, the event handler `events/smarthost-changed/10reload_services`
restarts the module services. The container builds `/etc/msmtprc` from the
`SMTP_*` variables at each start.

See also the `systemd/user/backuppc.service` file.

This setting discovery is just an example to understand how the module is
expected to work: it can be rewritten or discarded completely.


## Testing

The runner lives in `ns8-github-actions`, shared by every module. Install it once:

    curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
    install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin

Then, from this directory:

    run-ns8-tests <NODE_ADDR> ghcr.io/nethserver/backuppc:latest

Add `RUN_UI_TESTS=true` to also run the cases tagged `ui`, which capture the
module pages of cluster-admin in `tests/outputs/browser/screenshot/`.

The tests are made using [Robot Framework](https://robotframework.org/)

## UI translation

Translated with [Weblate](https://hosted.weblate.org/projects/ns8/).

To setup the translation process:

- add [GitHub Weblate app](https://docs.weblate.org/en/latest/admin/continuous.html#github-setup) to your repository
- add your repository to [hosted.weblate.org]((https://hosted.weblate.org) or ask a NethServer developer to add it to ns8 Weblate project
