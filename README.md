# ns8-backuppc

**English** · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

A [BackupPC](https://backuppc.github.io/backuppc/) server for [NethServer 8](https://github.com/NethServer/ns8-core).
BackupPC backs up your Linux, Windows and macOS computers over the network, with rsync over SSH, SMB or rsyncd.
It stores each file once, compresses it, and offers a web interface to browse and restore.
The module runs BackupPC 4.4.0 in one container, behind Traefik. Users log in with an LDAP user domain, or with one basic user.

```mermaid
flowchart LR
    B[Browser] -- "https://backuppc.example.org" --> T["Traefik :443"]
    subgraph NS8["NS8 node"]
        T -- "http 127.0.0.1:TCP_PORT" --> C
        C["backuppc-app container<br/>Apache + BackupPC"] --- V[("volumes<br/>data conf home logs")]
    end
    C -- "rsync over SSH :22" --> L[Linux, macOS]
    C -- "SMB :445" --> W1[Windows share]
    C -- "rsyncd :873" --> W2[Windows rsyncd]
```

BackupPC pulls the data. The computers do not push anything, they only have to accept the server.
Each computer has an owner. The owner logs in and sees only their own computers.

## Documentation

- [Admin guide](docs/admin-guide.md): install, Settings, logins and administrators, alerts, cluster backup, update, troubleshooting, and how to add Linux and Windows computers.
- [User guide](docs/user-guide.md): for the owner of a computer. Log in, start a backup, browse, restore.
- [Architecture](docs/architecture.md): container, volumes, variables, systemd units, actions and discovery.

## Quick start

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

The output returns the instance name, for example `backuppc1`. Then fill in the Settings page, or run:

```sh
api-cli run configure-module --agent module/backuppc1 --data - <<EOF
{
    "host": "backuppc.example.org",
    "lets_encrypt": false,
    "ldap_domain": "basic",
    "auth_user": "alice",
    "auth_pass": "Change-this-password",
    "admin_group": "",
    "admin_email": "admin@example.org"
}
EOF
```

Let's Encrypt needs a public domain name for `host`, pointing to the node. Set `lets_encrypt` to `true` only then.
HTTP is always redirected to HTTPS.

Open `https://backuppc.example.org` and log in. Then add your first computer. See [Add a Linux computer](docs/admin-guide.md#add-a-linux-computer-rsync-over-ssh).

![The Settings page of the module](docs/images/settings.png)

## Known limits

- The `data` volume, which holds the backups themselves, is not in the cluster backup. A restore brings back the settings and the host list, not the backup history.
- The first start of a new BackupPC version rewrites `config.pl`, and there is no way back. Back up the module before an update.
- The module writes the administrator list at each start. Do not edit `$Conf{CgiAdminUsers}` in the BackupPC interface.
- The pages of the BackupPC web interface come from BackupPC. The module does not translate them.
- The Windows procedures of the admin guide were run on Windows 11 with BackupPC 4.4.0 and cygwin-rsyncd 3.2.3.1. Other Windows versions may differ.

## Testing

The Robot Framework tests in [tests/](tests/) run on a fresh NS8 node. The runner lives in `ns8-github-actions`, shared by every module. Install it once:

    curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
    install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin

Then, from this directory:

    run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/backuppc:latest

Add `RUN_UI_TESTS=true` to also run the cases tagged `ui`. They capture the module pages of cluster-admin in `tests/outputs/browser/screenshot/`.

`build-images.sh` also runs a smoke test with podman before it builds the module image. It starts the container and checks the login, the administrator list, the mail setup, a restart after a kill, and a local backup and restore with a checksum. A failed check stops the build.

## Translations

The UI is translated into English, French, Italian, German, Spanish, Portuguese, Brazilian
Portuguese, Basque and Arabic, in `ui/public/i18n/<lang>/translation.json`. This README and the
pages of `docs/` are translated into French, Spanish, Italian and German, in `README.<lang>.md`
and `docs/<lang>/`.
