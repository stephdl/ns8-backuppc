# Admin guide

**English** · [Français](fr/admin-guide.md) · [Español](es/admin-guide.md) · [Italiano](it/admin-guide.md) · [Deutsch](de/admin-guide.md)

This guide is for the NS8 administrator who runs the module and adds computers to it. For the daily use of the web interface, see the [user guide](user-guide.md). For how it works inside, see the [architecture](architecture.md).

## Install

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

The output returns the instance name:

```json
{"module_id": "backuppc1", "image_name": "backuppc", "image_url": "ghcr.io/stephdl/backuppc:latest"}
```

This guide uses `backuppc1`. The module needs Traefik on the node. It asks for the right to set a Traefik route, and to read user domains.

## Settings

Open the module in the NS8 interface, then **Settings**. The same fields exist in the `configure-module` action.

![The Settings page](images/settings.png)

| Settings label | API field | Meaning |
|---|---|---|
| BackupPC hostname (FQDN) | `host` | Fully qualified name of the web interface, for example `backuppc.example.org`. It must contain a dot. The action fails with `domain_already_used_in_traefik` when another route uses it. |
| Request a Let's Encrypt certificate | `lets_encrypt` | `true` asks for a Let's Encrypt certificate. It needs a public name that points to the node. |
| Back up the BackupPC pool | `backup_pool` | `true` adds the `data` volume to the cluster backup. Off by default. See [Cluster backup](#cluster-backup). A missing key keeps the stored value. |
| Choose a user domain or basic authentication | `ldap_domain` | `basic` for one local user, or the name of a user domain for LDAP login. |
| Username | `auth_user` | The basic user. Used only with `basic`. |
| Password | `auth_pass` | The password of the basic user. Used only with `basic`. In basic mode, an empty value keeps the stored password. |
| Administrators group | `admin_group` | A group of the user domain. Its members are BackupPC administrators. LDAP only. |
| not in the page | `admin_email` | The address that receives the BackupPC alerts. |
| not in the page | `http2https` | Ignored. Kept for old API callers. HTTP is always redirected to HTTPS. |

Some points:

- `host`, `lets_encrypt`, `ldap_domain`, `auth_pass` and `auth_user` are required by the API. In LDAP mode, send empty strings for `auth_user` and `auth_pass`. In basic mode, `auth_user` must hold a value. `auth_pass` must hold a value too, unless a password is already stored: an empty `auth_pass` keeps it.
- On a new install, an absent `admin_group` becomes `domain admins`. On an existing instance, an absent key keeps the stored value. An empty string means the legacy administrators, see [Administrators](#administrators).
- `admin_email` is not in the Settings page. Set it with the API. An empty value leaves `$Conf{EMailAdminUserName}` as it is, so it does not undo an address set before. To go back to the default, set `$Conf{EMailAdminUserName}` to `backuppc` by hand, with `runagent -m backuppc1 podman exec backuppc-app backuppc-set-conf EMailAdminUserName backuppc`. A missing key keeps the stored value.
- The Settings page sends only `host`, `lets_encrypt`, `ldap_domain`, `auth_user`, `auth_pass`, `admin_group` and `backup_pool`. It never shows the stored password, and an empty field keeps it. Saving it never changes `admin_email`.

Example with an LDAP user domain:

```sh
api-cli run configure-module --agent module/backuppc1 --data - <<EOF
{
    "host": "backuppc.example.org",
    "lets_encrypt": false,
    "ldap_domain": "example.org",
    "auth_user": "",
    "auth_pass": "",
    "admin_group": "domain admins",
    "admin_email": "admin@example.org"
}
EOF
```

Read the settings back with:

```sh
api-cli run get-configuration --agent module/backuppc1
```

The answer also lists the user domains you can choose, in `user_domains_list`. It never returns `auth_pass`.

The module keeps `auth_pass` in `state/secrets/auth.env`, mode 0600, not in the module environment or in Redis. The cluster backup of the module holds this file, so a restore keeps the basic password.

## Login: LDAP or basic

Apache asks for a login before BackupPC shows anything. There is no anonymous page.

**LDAP.** Choose a user domain in `ldap_domain`. Users log in with their user name and their domain password. The user name is the `uid` on an OpenLDAP domain and `sAMAccountName` on Active Directory. Only entries of class `person` can log in. The case of the login does not matter, BackupPC sees the name as stored in LDAP. The module finds the LDAP server by itself, see [discovery](architecture.md#ldap-discovery). A restart of the module services follows each change of the user domain.

**Basic.** Choose `basic`. One user, set by `auth_user` and `auth_pass`, logs in. The password is stored as a bcrypt hash in the container. Use basic for a small site, or for a first test. It has one account, so every computer is seen by an administrator.

## Administrators

An administrator sees all computers and the whole configuration. The module writes `$Conf{CgiAdminUsers}` at each start of the container. The list depends on the login:

- LDAP with `admin_group` set: the members of that group, and nobody else. If the group does not exist or is empty, only `backuppc` stays.
- LDAP without `admin_group` (empty): the value `backuppc administrator`, as in older releases. BackupPC reads it as two names, so the users `backuppc` and `administrator` are administrators. The names are compared without case, so the Active Directory account `Administrator` is an administrator too. Set `admin_group` to avoid this.
- Basic: `backuppc` and `auth_user`.

Group members are read when the service starts, and every hour by the `backuppc-admins.timer` unit. No restart is needed, running backups go on. To apply a change at once:

```sh
runagent -m backuppc1 systemctl --user start backuppc-admins.service
```

The group is read with these rules:

- On OpenLDAP the group is a `posixGroup` found by its `cn`. On Active Directory it is a `group` found by its `sAMAccountName`.
- On Active Directory, nested groups and computers are skipped.
- A member whose name holds a blank is skipped, with a warning in the journal. The list is split on blanks, so "John Smith" would make "John" an administrator.
- If the LDAP server cannot be reached, the last known list stays.

Names are compared without case, and only whole names match. In LDAP mode with a group, hand edits of `$Conf{CgiAdminUsers}` are replaced at the next refresh. In the other modes, names you add by hand stay. A value of `*` set by hand, meaning everybody, stays too, except when a group is in use.

## Rights per computer

A user who is not an administrator sees only the computers they own. A computer has two ownership fields in the BackupPC host list (**Edit Hosts**, administrators only):

- `user`: the owner. One name.
- `moreUsers`: more users, separated by commas. They get the same rights as the owner.

The names must match the login name. Case does not matter. The module applies a patch for this, so `doe` is never mistaken for `john.doe`.

![The host list](images/host-list.png)

## Alerts and mail

BackupPC sends alerts to `$Conf{EMailAdminUserName}`, set by `admin_email`. It sends mails about missing backups to the owner of the computer. On an LDAP login, `$Conf{EMailUserDestDomain}` becomes `@` followed by the user domain, but only if it was empty. So the owner `alice` gets mail at `alice@example.org`.

The container sends mail through `msmtp`, with the cluster smarthost. The module reads the smarthost at each start of the container. When the smarthost changes, the services restart within a few seconds, and the container builds a new `/etc/msmtprc`. The sender is the smarthost user name when it looks like an address. Otherwise it is `backuppc@` followed by the node name. The sender set in BackupPC (`EMailFromUserName`) does not change this.

Test the mail from the node. Replace the address with a mailbox you can read:

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app /usr/local/BackupPC/bin/BackupPC_sendEmail -u admin@example.org
```

The command prints one line and exits with 0:

```
Sending test email using /usr/sbin/sendmail -t -f backuppc
```

It does not tell you that the mail left. Look in the mailbox, or in the log of the mail server. The mail has the subject `BackupPC test email`. The sender is `backuppc@node1.example.org`, the node name, since the smarthost has no user. The `-f backuppc` in the line above is replaced by `msmtp`. A node of the cluster can send through the NS8 mail module without a login.

## Cluster backup

The module is part of the NS8 cluster backup. It saves the module environment and three volumes: `conf`, `home` and `logs`. It saves `data` too when **Back up the BackupPC pool** is on.

- `conf` holds `config.pl`, the host list and the per host settings.
- `home` holds the SSH keys of BackupPC. The computers that trust them keep working after a restore.
- `logs` holds the BackupPC logs.
- `data` holds the backups themselves, the pool. It is not saved by default, because it can make the cluster backup far too big.

To save the pool, turn on **Back up the BackupPC pool** in Settings, or send `backup_pool: true` to `configure-module`. It is off on a new install and after an update. When it is on, the module stops BackupPC at the start of each cluster backup, and starts it again at the end. BackupPC starts again even when the cluster backup fails. A BackupPC backup that runs at that moment is cut. BackupPC marks it partial and runs it again later. On a big pool, BackupPC stays down for the whole cluster backup. If you stopped BackupPC yourself, the cluster backup leaves it stopped.

A restore brings back:

- the settings: host name, login mode, basic user and password, admin group and alert address,
- the host list and the settings of each computer,
- `config.pl`, and the SSH keys with `known_hosts`. A computer that trusted the old keys accepts the restored module with no change,
- the pool and the backup history, only if the pool option was on when the backup was made. The option is on again after the restore.

Without the pool, a restore does not bring back the backup history. The pool starts empty, the host pages say `This PC has never been backed up!!`, and the summary lists the computers as hosts with no backups. The page of a computer may still show its old status line, for example `idle (restore done)` with an old date. This comes from the status file in the `logs` volume.

When you restore on a node where the original instance still runs, the new instance has the same host name. Both then answer for it in Traefik. Change the host name of one of them in Settings first, or remove the original.

Turn the pool option on, or back up the `data` volume with another tool, if you need the history after a loss of the disk.

A restore, a clone and a move turn Let's Encrypt off, because the DNS may still point to the old node. Turn it on again in Settings when the host name points to the new one.

## Update

Update from the Software center, or with `update-module`. The update:

- removes the old `DOCKER_BACKUPPC_IMAGE` key of the former image,
- turns on the HTTPS redirect when an old install had it off,
- restarts the services,
- enables the hourly administrator refresh on installs that did not have it.

The first start of a new BackupPC version runs `configure.pl`, which rewrites `config.pl` in the `conf` volume. There is no way back. Make a backup of the module before you update.

## Uninstall

```sh
remove-module --no-preserve backuppc1
```

`--no-preserve` also deletes the volumes, so the backups are lost. The command removes the Traefik route too.

## Add a Linux computer (rsync over SSH)

BackupPC logs in as `root` on the computer with an SSH key, then runs `rsync`. Root is needed to read every file, and to restore them with their owners.

In the examples:

- the BackupPC instance is `backuppc1`,
- the computer is `linux-pc1`, with the address `192.0.2.10`,
- its owner is `alice`.

**Before you start.** The computer needs `sshd` and `rsync`, and the node must reach port 22 of the computer. The root login must accept a key. On most distributions this is the default (`PermitRootLogin prohibit-password`).

**1. Read the public key of BackupPC.** The module creates an ed25519 key and an RSA key at its first start.

```sh
runagent -m backuppc1 podman exec backuppc-app cat /home/backuppc/.ssh/id_ed25519.pub
```

The answer is one line, like `ssh-ed25519 AAAAC3...example backuppc@backuppc`.

**2. Allow the key on the computer.** On `linux-pc1`, as root, replace the text with the line from step 1:

```sh
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo 'ssh-ed25519 AAAAC3...example backuppc@backuppc' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
```

**3. Test the login from BackupPC.** BackupPC runs `ssh` as the user `backuppc`. This step also records the host key of the computer. Without it, the first backup fails.

```sh
runagent -m backuppc1 podman exec -ti -u backuppc backuppc-app ssh -o StrictHostKeyChecking=accept-new root@192.0.2.10 whoami
```

The last line of the answer must be `root`, without a password prompt. Before it you see `Warning: Permanently added '192.0.2.10' (ED25519) to the list of known hosts.` On an old `sshd` you may also see a few lines that start with `** WARNING: connection is not using a post-quantum key exchange algorithm`. This noise is normal. The backup works with it.

**4. Check that rsync runs on the computer.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app ssh root@192.0.2.10 rsync --version
```

The first line shows the rsync version, for example `rsync  version 3.2.7  protocol version 31`.

**5. Add the computer.** Log in to BackupPC as an administrator. Click **Edit Hosts**. The table has the columns `host`, `dhcp`, `user` and `moreUsers`. Click **Add** and fill in:

- `host`: `linux-pc1`
- `dhcp`: leave it unticked
- `user`: `alice`. It must be a login name that exists.
- `moreUsers`: empty

Click **Save**. The line `linux-pc1	0	alice` appears in `/etc/backuppc/hosts`.

**6. Set the address and the transfer.** Choose `linux-pc1` in **Select a host...**, then click **Edit Config**. The page has four tabs: **Backup Settings**, **Email**, **Schedule** and **Xfer**. Every setting has an **Override** box. Tick it, or the value does not count for this computer. Click **Save** before you go to another tab.

- Tab **Xfer**, section **Xfer Settings**: tick **Override** for `XferMethod` and choose `rsync`. The default of the module is `smb`, so this change is needed. The page reloads and shows the section **Rsync Settings**.
- Tab **Xfer**, section **Rsync Settings**: tick **Override** for `RsyncShareName`. The default is `/`. Replace it with the folder to save, for example `/home`. Click **Add** for more folders.
- Tab **Backup Settings**, section **Client Lookup**: tick **Override** for `ClientNameAlias`, click **Add**, and type `192.0.2.10`.

The settings go to `/etc/backuppc/pc/linux-pc1.pl` in the container (volume `conf`).

If the name `linux-pc1` resolves in DNS, `ClientNameAlias` is not needed. Set it anyway: a name that resolves to another address sends the backup to the wrong place.

**7. Run the first full backup.** Select `linux-pc1`, then click **Start Full Backup**. A page asks **Are you sure?**. Click **Start Full Backup** again. Open the host page after a few minutes.

![The summary of a computer](images/host-summary.png)

The backup works when the host page says `Last status is state "idle" (done)`, and the **Backup Summary** table has a line of type `full` with `0` in the column `#Xfer errs`. The `LOG file` of the computer holds a line like this:

```
full backup 0 complete, 1049 files, 2304751549 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)
```

The `XferLOG` has the line `Done: 0 errors, ...` in the middle, and `DoneGen: 0 errors, ...` near the end.

**Common errors.**

- `host not found`: the name does not resolve from the container. Set `ClientNameAlias` to the IP address, or fix the DNS of the node.
- `no ping response`: BackupPC pings the computer before it starts. The ping works from the container by default. Allow ICMP on the computer, or set `PingCmd` to `/bin/true` for it.
- `Permission denied (publickey)`: the key is not in `/root/.ssh/authorized_keys`, or `sshd` refuses root. Check the file permissions in step 2 and `PermitRootLogin`.
- `Host key verification failed`: step 3 was not done, or the host key of the computer changed. Remove the old line from `/home/backuppc/.ssh/known_hosts` and run step 3 again.
- `rsync: command not found`: install `rsync` on the computer.
- The backup fails or saves nothing for one share: a folder of `RsyncShareName` does not exist on the computer, or is misspelled. Check each entry on the computer, then read the `XferLOG` of the failed backup for the rsync error. The BackupPC message for this case was not recorded.
- Timeout or `No route to host`: a firewall blocks port 22 between the node and the computer.

macOS works the same way, with rsync over SSH. Turn on **Remote Login** in the system settings. BackupPC logs in as `root`, and macOS refuses root SSH by default, so root must accept the BackupPC key for SSH, as in the Linux procedure. This was not run on a Mac.

## Add a Windows computer (SMB)

BackupPC reads the files through the Windows file sharing, with `smbclient`. No software to install on the computer. The steps were run on Windows 11 with BackupPC 4.4.0.

In the examples the computer is `win-pc1`, with the address `192.0.2.20`, and its owner is `alice`.

**1. Prepare Windows.** Create an account for BackupPC, a folder and a share. Run this in a PowerShell opened as administrator:

```powershell
New-LocalUser -Name backuppc -Password (ConvertTo-SecureString '<password>' -AsPlainText -Force) -PasswordNeverExpires -AccountNeverExpires
New-Item -ItemType Directory C:\Users\Public\Documents\demo
New-SmbShare -Name demo -Path C:\Users\Public\Documents\demo -ReadAccess backuppc
icacls C:\Users\Public\Documents\demo /grant "backuppc:(OI)(CI)R"
```

The last line is needed. The right on the share is not enough: without the right on the folder itself, the backup stops with `NT_STATUS_ACCESS_DENIED`. A normal local account works, it does not need to be an administrator.

The node must reach port 445 of the computer. On a Windows 11 network profile of type Public, the rule **File and Printer Sharing (restrictive) (SMB-In)** is on and answers a node on the same subnet. A node on another subnet needs its own rule.

**2. Test the share from BackupPC.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app smbclient -L //192.0.2.20 -U backuppc
```

Enter the password when asked. The share list must show `demo`:

```
	Sharename       Type      Comment
	---------       ----      -------
	ADMIN$          Disk      Remote Admin
	C$              Disk      Default share
	demo            Disk
	IPC$            IPC       Remote IPC
SMB1 disabled -- no workgroup available
```

The last line is normal.

**3. Add the computer.** In BackupPC, **Edit Hosts**, **Add**: `host` `win-pc1`, `user` `alice`. **Save**.

**4. Set the transfer.** Choose `win-pc1` in **Select a host...**, then **Edit Config**. Tick **Override** for each setting, and click **Save** before you change tab.

- Tab **Xfer**, `XferMethod`: `smb`. This is already the default of the module.
- Tab **Xfer**, `SmbShareName`: replace the default `C$` with `demo`.
- Tab **Xfer**, `SmbShareUserName`: `backuppc`
- Tab **Xfer**, `SmbSharePasswd`: the password of that account
- Tab **Backup Settings**, `ClientNameAlias`: `192.0.2.20`

**5. Run the first full backup.** **Start Full Backup**, then confirm. Check the host page as for Linux. The `LOG file` shows `full backup 0 complete, 3 files, ... 0 xferErrs (0 bad files, 0 bad shares, 0 other)`.

A failed first try leaves a backup of type `partial`. This is normal. The next try reuses it.

**Common errors.** BackupPC shows them in the `LOG file` and the `XferLOG`, and the host state becomes `idle (backup failed)`.

- `host not found`: use `ClientNameAlias`. A name can also resolve to a wrong address through the search domain of the node.
- `Got fatal error during xfer (session setup failed: NT_STATUS_LOGON_FAILURE)`: the user name or the password is wrong.
- `Got fatal error during xfer (tree connect failed: NT_STATUS_BAD_NETWORK_NAME)`: the share name is wrong. List the shares with step 2.
- `Got fatal error during xfer (NT_STATUS_ACCESS_DENIED listing \*)`: the account has no read right on the folder. Run the `icacls` line of step 1.
- `Got fatal error during xfer (No files dumped for share demo)`: the node cannot reach port 445, a firewall blocks it. Step 2 shows the real cause: `Connection to 192.0.2.20 failed (Error NT_STATUS_IO_TIMEOUT)`.

## Add a Windows computer (rsyncd)

An rsync daemon runs on the computer. It needs software on Windows, but no Windows account at backup time. The steps were run on Windows 11 with BackupPC 4.4.0 and cygwin-rsyncd 3.2.3.1.

In the examples the computer is `win-pc2`, with the address `192.0.2.20`. The node has the address `192.0.2.10`. The owner is `alice`.

**1. Install the daemon.** Use the installer of the BackupPC project, [cygwin-rsyncd](https://github.com/backuppc/cygwin-rsyncd), release 3.2.3.1. The file is `cygwin-rsyncd-3.2.3.1_installer.exe`. It is not code signed, so Windows SmartScreen warns you if you start it with a double click. To install it without a window, in a PowerShell opened as administrator:

```powershell
Start-Process -FilePath .\cygwin-rsyncd-3.2.3.1_installer.exe -ArgumentList '/S' -Wait
Get-Service RsyncServer
```

The installer puts the files in `C:\rsyncd` and starts the service `RsyncServer`, set to start automatically. It does not create a firewall rule.

**2. Configure the daemon.** The installer file `C:\rsyncd\rsyncd.conf` has a module `[cDrive]` with `auth users = UUU` and `hosts allow = 192.1.1.100, 192.1.1.101`. Replace the module with your own, for example:

```
[docs]
    path = /cygdrive/c/Users/Public/Documents/demo
    comment = Demo folder
    strict modes = false
    auth users = backup
    secrets file = c:/rsyncd/rsyncd.secrets
    hosts allow = 192.0.2.10
    read only = true
    list = true
    charset=utf-8
```

`hosts allow` must hold the address of the node. Otherwise the backup fails with `@ERROR: access denied`. `read only = true` is enough for backups. Use `false` if you want to restore files to this computer.

Add the user to `C:\rsyncd\rsyncd.secrets`, as a line `backup:<password>`. The installer file holds only comments. Then restart the service:

```powershell
Restart-Service RsyncServer
```

**3. Open port 873.** The firewall step is needed. Without it the backup hangs and gives no error.

```powershell
New-NetFirewallRule -DisplayName 'rsyncd BackupPC' -Direction Inbound -Protocol TCP -LocalPort 873 -RemoteAddress 192.0.2.10 -Action Allow
```

**4. Add the computer.** In BackupPC, **Edit Hosts**, **Add**: `host` `win-pc2`, `user` `alice`. **Save**.

**5. Set the transfer.** Choose `win-pc2`, **Edit Config**. Tick **Override** for each setting, and click **Save** before you change tab.

- Tab **Xfer**, `XferMethod`: `rsyncd`. The page reloads and shows the section **Rsyncd Settings**.
- Tab **Xfer**, `RsyncShareName`: replace the default `/` with `docs`.
- Tab **Xfer**, `RsyncdUserName`: `backup`
- Tab **Xfer**, `RsyncdPasswd`: the password of the secrets file
- Tab **Backup Settings**, `ClientNameAlias`: `192.0.2.20`. Set it before the first backup, or BackupPC tries the name `win-pc2` first.

`RsyncdClientPort` stays at `873`.

**6. Run the first full backup.** **Start Full Backup**, then confirm. The `LOG file` shows `full backup 0 complete, 3 files, 59 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)`. In `C:\rsyncd\rsyncd.log` you see `rsync allowed access on module docs from ... (192.0.2.10)`.

**Common errors.** The text after `@ERROR` is in the `XferLOG`. Read it with `BackupPC_zcat`, as the user `backuppc`.

- `host not found`: use `ClientNameAlias`.
- `@ERROR: access denied to docs from ... (192.0.2.10)`, then `rsync error: error starting client-server protocol (code 5)` and `Got fatal error during xfer (No files dumped for share docs)`: `hosts allow` in `rsyncd.conf` does not hold the node address.
- `@ERROR: auth failed on module docs`: the user or the password differs from the secrets file.
- `@ERROR: Unknown module 'docz'`: `RsyncShareName` does not match the module name in `rsyncd.conf`.
- No error, and the host stays in `backup in progress`: a firewall blocks port 873. rsync waits up to 20 hours. Check from the node with `nc -zv 192.0.2.20 873`, then stop the backup with **Stop/Dequeue Backup**.

## Troubleshooting

Check the services:

```sh
runagent -m backuppc1 systemctl --user status backuppc.service backuppc-app.service
```

Read the logs, as root on the node. Apache and BackupPC write to the journal of the module:

```sh
journalctl -t backuppc1 -n 100
```

Open a shell in the container, or a shell as the module user:

```sh
runagent -m backuppc1 podman exec -ti backuppc-app sh
runagent -m backuppc1
```

Common problems:

- **The page answers 401 or loops on the login.** In LDAP mode, check that the user domain is reachable, and that the user is an entry of class `person`. In basic mode, save the Settings again.
- **A user logs in but sees no computer.** The login name must match `user` or `moreUsers` of the computer. Check the host list.
- **A user must be an administrator but is not.** Check `admin_group`, then run `backuppc-admins.service` by hand and read the journal for `Group ... not found`.
- **No mail.** Configure the smarthost of the cluster, then run the mail test above.
- **The first start takes a while.** The container creates a 4096 bit RSA key and fixes the volume owners. The module waits up to 120 seconds for it.
- **The save of Settings fails with `domain_already_used_in_traefik`.** Another route uses the name. Choose another `host`.
