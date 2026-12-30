# Architektur

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · **Deutsch**

Wie ns8-backuppc intern funktioniert. Die tägliche Nutzung des Moduls beschreibt das [Administratorhandbuch](admin-guide.md).

## Überblick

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

Das Modul hat einen Pod, `backuppc`, mit einem Container, `backuppc-app`. Der Pod veröffentlicht Port 80 nur auf `127.0.0.1:TCP_PORT`. Traefik ist der einzige Zugang. `TCP_PORT` wird von NS8 vergeben (`org.nethserver.tcp-ports-demand=1`).

Der Pod verwendet `slirp4netns` mit `allow_host_loopback`. Er ergänzt den Namen `accountprovider` für `10.0.2.2`, das ist der Knoten aus Sicht des Pods.

## Images

`build-images.sh` erzeugt zwei Images:

- `ghcr.io/stephdl/backuppc`: das Modul-Image. Es enthält `imageroot/` (Aktionen, Units, Hilfsskripte) und die gebaute Benutzeroberfläche.
- `ghcr.io/stephdl/backuppc-app`: der BackupPC-Container, gebaut aus `backuppc-app/Containerfile`.

Das Modul-Image nennt das andere in seinem Label `org.nethserver.images`. NS8 speichert es als `BACKUPPC_APP_IMAGE` in der Umgebung des Moduls.

Das Container-Image basiert auf Alpine 3.25. Eine Build-Stufe kompiliert BackupPC-XS 0.62 und rsync-bpc 3.1.3.3 und installiert BackupPC 4.4.0 und `Net::FTP::AutoReconnect`. Das fertige Image enthält keinen Compiler. Es ergänzt Apache mit `mod_authnz_ldap`, `msmtp`, `rsync`, den OpenSSH-Client, `smbclient`, `par2`, `rrdtool` und `s6-overlay`.

Auf BackupPC werden zwei Patches angewendet:

- `0001-data-dumper.patch`: die Upstream-Korrektur für `Data::Dumper` in `configure.pl` und beim Schreiben von `config.pl`.
- `0002-cgi-permission.patch`: Administratoren und Hostbesitzer werden über den exakten Namen erkannt, ohne Beachtung der Groß- und Kleinschreibung. Upstream verglich eine Teilzeichenfolge.

Bevor `build-images.sh` das Modul-Image baut, führt es einen Smoke-Test an einem frischen Container aus. Siehe [Tests](../../README.de.md#tests).

## Container und s6-Dienste

Der Container läuft unter s6-overlay (`/init`). Er startet als root, um die Besitzer der Volumes zu korrigieren und Apache zu starten. BackupPC und die Apache-Worker laufen als Benutzer `backuppc` (uid und gid 1000).

Drei s6-Dienste:

- `init-backuppc` (oneshot): führt `backuppc-init` aus. Es bereitet alles vor und schreibt dann `/run/backuppc-init.done`.
- `backuppc`: der BackupPC-Daemon, als `backuppc`. Er wartet auf `init-backuppc`.
- `httpd`: Apache im Vordergrund. Er wartet ebenfalls auf `init-backuppc`.

Schlägt `init-backuppc` fehl, stoppt der Container (`S6_BEHAVIOUR_IF_STAGE2_FAILS=2`). Das Warten hat keine Zeitbegrenzung (`S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0`).

Was `backuppc-init` tut, der Reihe nach:

1. Legt die Ordner an und korrigiert den Besitzer von `conf`, `logs` und `home`. Den Pool `data` durchläuft es nicht.
2. Löscht eine veraltete `config.ple`, die das alte Image hinterlassen hat.
3. Setzt die Zeitzone aus `TZ`.
4. Erzeugt `id_rsa` (4096 bit) und `id_ed25519` in `/home/backuppc/.ssh`, falls sie fehlen.
5. Führt `configure.pl` von BackupPC aus. Bei jedem Start aktualisiert es `config.pl` im Volume `conf`, wenn sich die Version geändert hat.
6. Führt `backuppc-set-admins` aus, das `$Conf{CgiAdminUsers}` schreibt.
7. Setzt `$Conf{EMailAdminUserName}` aus `ADMIN_EMAIL`, wenn diese nicht leer ist. Bei LDAP setzt es `$Conf{EMailUserDestDomain}` auf `@` und die Domäne, nur wenn der Wert leer war.
8. Schreibt `/etc/msmtprc` aus den Variablen `SMTP_*`.
9. Schreibt die Apache-Include-Datei für die Authentifizierung, `/etc/apache2/backuppc-auth.conf`: LDAP (`AuthLDAPURL`, aus den Variablen `LDAP_*` gebildet) oder eine bcrypt-`htpasswd`-Datei für Basic.

Apache liefert BackupPC mit `ScriptAlias /index.cgi` und `mod_cgi` im Prefork-Modus aus. Seine Logs gehen nach stdout und stderr und landen damit im Journal.

Hilfsskripte im Container:

- `backuppc-set-conf NAME VALUE [--if-equal CURRENT]`: setzt eine einzeilige Zeichenfolge in `config.pl`.
- `backuppc-set-admins`: berechnet die Administratorenliste. Es merkt sich die geschriebenen Namen in `/etc/backuppc/.managed-admins` und kann so eine manuelle Änderung von seinen eigenen Namen unterscheiden.

## Volumes

| Volume | Im Container | Inhalt | In der Cluster-Sicherung |
|---|---|---|---|
| `data` | `/var/lib/backuppc` | Der Backup-Pool und die Backups aller Computer | nur mit `BACKUP_POOL` |
| `conf` | `/etc/backuppc` | `config.pl`, `hosts`, `pc/*.pl`, `.managed-admins` | ja |
| `home` | `/home/backuppc` | `.ssh`: Schlüssel und `known_hosts` von BackupPC | ja |
| `logs` | `/www/logs` | BackupPC-Logs | ja |

Die Liste der gesicherten Volumes steht in `imageroot/etc/state-include.conf`. Die Umgebungsdatei des Moduls wird ebenfalls gesichert. `data` steht in dieser Liste, eine Wiederherstellung bindet das Pool-Volume also immer ein. `imageroot/etc/state-exclude.conf` hält es aus dem Backup heraus, sofern `BACKUP_POOL` nicht `True` ist. Siehe [Hooks der Cluster-Sicherung](#hooks-der-cluster-sicherung).

## Umgebungsvariablen

Das Modul speichert seine Einstellungen in `state/environment`. Die wichtigsten Schlüssel:

| Schlüssel | Gesetzt von | Bedeutung |
|---|---|---|
| `TRAEFIK_HOST` | configure-module | Hostname der Weboberfläche |
| `TRAEFIK_LETS_ENCRYPT` | configure-module | `True` oder `False` |
| `TRAEFIK_HTTP2HTTPS` | configure-module | Immer `True` |
| `LDAP_DOMAIN` | configure-module | Die Benutzerdomäne oder `basic` |
| `AUTH_METHOD` | configure-module | `BASIC` oder `LDAP` |
| `AUTH_USER` | configure-module | Der Basic-Benutzer |
| `ADMIN_GROUP` | configure-module | Administratorengruppe. Wird von `discover-ldap` gelesen, nicht an den Container übergeben |
| `ADMIN_EMAIL` | configure-module | Adresse für die Benachrichtigungen |
| `BACKUP_POOL` | configure-module | `True` nimmt das Volume `data` in die Cluster-Sicherung auf. Fehlt der Wert, ist die Option aus. Wird nicht an den Container übergeben |
| `BACKUPPC_APP_IMAGE` | NS8 | Image des Containers |
| `TCP_PORT` | NS8 | Lokaler Port der Traefik-Route |

Das Basic-Passwort steht nicht in der Umgebung, die der Core nach Redis kopiert. `configure-module` schreibt es nach `state/secrets/auth.env` (`AUTH_PASS=...`, Modus 0600, Verzeichnis 0700). `state-include.conf` führt `state/secrets` auf, die Cluster-Sicherung enthält es also. Wiederherstellung und Klonen bringen die Datei zurück, dann liest `configure-module` sie.

Weitere Dateien in `state/`, von den Hilfsskripten geschrieben: `smarthost.env`, `discovery_ldap.env` und `timezone.env`.

Die Unit `backuppc-app.service` übergibt diese Variablen an den Container: `AUTH_METHOD`, `AUTH_USER`, `LDAP_*`, `SMTP_*`, `BPC_ADMIN_USERS`, `ADMIN_EMAIL` und `TZ`. `AUTH_PASS` kommt aus `--env-file=state/secrets/auth.env`. Ein `ExecStartPre` legt eine leere Datei an, wenn sie fehlt, weil podman bei einer fehlenden env-Datei fehlschlägt.

Die Variablen `LDAP_*` kommen von `discover-ldap`: `LDAP_HOST`, `LDAP_BIND_DN`, `LDAP_BIND_PW`, `LDAP_BASE_DN`, `LDAP_ATTRIBUTE` und `LDAP_SCOPE`. Die Variablen `SMTP_*` kommen von `discover-smarthost`.

## Systemd-Units

Alle Units laufen in der Benutzersitzung des Moduls (`systemctl --user`).

| Unit | Aufgabe |
|---|---|
| `backuppc.service` | Erstellt und startet den Pod. `Requires` die App-Unit. |
| `backuppc-app.service` | Führt den Container mit `podman run` aus. `BindsTo` die Pod-Unit. |
| `backuppc-admins.service` | Oneshot. Führt `discover-ldap` und dann `refresh-admins` aus. Wird übersprungen, wenn der Container fehlt oder seine Initialisierung nicht abgeschlossen ist. |
| `backuppc-admins.timer` | Startet die obige Unit jede Stunde (`OnCalendar=hourly`, `Persistent=true`). Wird von `configure-module` aktiviert. |

Bevor `backuppc-app.service` den Container startet, führt sie `discover-smarthost` (ein Fehler wird ignoriert), `discover-ldap` und `expand-configuration` aus. Nach dem Start führt sie `wait-startup` aus, das bis zu 120 Sekunden auf `/run/backuppc-init.done` wartet. Die Unit hat `TimeoutStartSec=300`. Sie fügt die Capability `NET_RAW` hinzu, damit BackupPC pingen kann.

## Aktionen

| Aktion | Was sie tut |
|---|---|
| `configure-module` | Prüft, ob der Hostname in Traefik frei ist. Schreibt die Umgebung. Bindet die Benutzerdomäne. Setzt die Traefik-Route (immer mit HTTPS-Umleitung). Aktiviert und startet `backuppc.service` neu, aktiviert den Administratoren-Timer. |
| `get-configuration` | Gibt die Einstellungen und die Liste der Benutzerdomänen zurück. `auth_pass` gibt sie nie zurück. |
| `get-health` | Gibt die Belegung der Festplatte zurück, auf der das Volume `data` liegt, Standardspeicher oder zusätzliches Volume. `disk` enthält `total`, `used`, `free`, `percent` und `mount`. `mount` ist der Einhängepunkt der Festplatte, etwa `/mnt/data`, nur bei einem Volume auf einer zusätzlichen Festplatte. Beim Standardspeicher ist er `null`. Er ist `null`, wenn das Volume nicht gelesen werden kann. `stopped_by_backup` ist `true`, solange das Cluster-Backup BackupPC angehalten hat. |
| `clone-module` | Führt `configure-module` mit den Einstellungen der Quellinstanz aus. |
| `restore-module` | Kopiert die Einstellungen aus der gespeicherten Umgebung und führt dann `configure-module` aus. |
| `destroy-module` | Löscht die Traefik-Route. |

Die Eingabe von `configure-module` wird gegen `validate-input.json` geprüft. Die Antwort von `get-configuration` gegen `validate-output.json`.

`update-module.d/` läuft bei jeder Aktualisierung:

- `05remove_old_image_env`: entfernt `DOCKER_BACKUPPC_IMAGE`.
- `07move_auth_pass`: verschiebt `AUTH_PASS` aus der Umgebung nach `state/secrets/auth.env` und entfernt es dann aus der Umgebung. Zuerst wird die Datei geschrieben, ein Fehler verliert das Passwort also nie. Ein zweiter Lauf tut nichts.
- `10force_https`: setzt die Traefik-Route erneut, mit der HTTPS-Umleitung.
- `20restart`: startet die Dienste neu und aktiviert den Administratoren-Timer bei alten Installationen.

## Hooks der Cluster-Sicherung

Der Core führt `bin/module-dump-state` vor der Cluster-Sicherung aus und `bin/module-cleanup-state` nach einer erfolgreichen. Der Core hält die Sperre `state/.module-backup.lock` während des gesamten Backups. Er liest `state-exclude.conf` nach `module-dump-state`.

`module-dump-state` schreibt `state-exclude.conf` bei jedem Backup neu aus `BACKUP_POOL`. Eine Aktualisierung bringt die mitgelieferte Datei zurück, die `data` ausschließt, und das nächste Backup schreibt sie wieder. Ist `BACKUP_POOL` aus, stoppt es nichts. Ist die Option an und `backuppc-app.service` aktiv, dann:

1. schreibt es das Flag `$XDG_RUNTIME_DIR/backuppc-stopped-by-backup`. Es liegt nicht in `state/`, das gesichert wird,
2. startet es eine transiente Benutzer-Unit mit `systemd-run --user --collect`. Die Unit führt `flock` auf der Backup-Sperre aus, dann `module-cleanup-state`. Startet diese Unit nicht, bricht das Backup ab und nichts wird gestoppt,
3. stoppt es `backuppc-app.service` und `backuppc.service`.

`module-cleanup-state` startet `backuppc.service` und `backuppc-app.service`, wenn das Flag existiert, und entfernt dann das Flag. Der Core führt es nicht aus, wenn restic fehlschlägt. Die Sperre wird freigegeben, wenn das Backup endet, erfolgreich oder nicht, dann führt die transiente Unit es aus. Nach einem erfolgreichen Backup findet der zweite Lauf kein Flag und tut nichts. War BackupPC bereits gestoppt, wird kein Flag geschrieben und die Hooks starten es nicht.

## Ereignisse

- `user-domain-changed`: Ist es die Domäne des Moduls, wird `backuppc.service` neu gestartet.
- `smarthost-changed`: startet die Moduldienste neu, weil der Container `SMTP_*` nur beim Start liest.

## LDAP-Erkennung

`bin/discover-ldap` fragt den Kontenanbieter nach der Benutzerdomäne `LDAP_DOMAIN`. Es schreibt `discovery_ldap.env` mit dem Bind-DN, dem Passwort, dem Base-DN und dem Host. Der Host ist immer `ldap://10.0.2.2:PORT`, der Proxy des Kontenanbieters auf dem Knoten. Das Anmeldeattribut ist `uid` bei einer OpenLDAP-Domäne und `sAMAccountName` bei Active Directory.

Ist die Domäne nicht verfügbar, zum Beispiel während einer Wiederherstellung, schreibt es einen Ersatzwert, der ins Leere zeigt. Das Ereignis `user-domain-changed` korrigiert ihn, sobald die Domäne wieder da ist.

Es liest außerdem die Mitglieder von `ADMIN_GROUP` und speichert sie in `BPC_ADMIN_USERS`. Die Regeln stehen unter [Administratoren](admin-guide.md#administratoren). `refresh-admins` führt dann `backuppc-set-admins` im laufenden Container aus, ohne Neustart.

## Smarthost-Erkennung

`bin/discover-smarthost` liest die Smarthost-Einstellungen des Clusters aus dem lokalen Redis-Replikat. Es schreibt `state/smarthost.env`: Host, Port, Benutzer, Passwort, TLS-Modus und Zertifikatsprüfung sowie den Knotennamen für die Mail-Domäne. Der Container erzeugt daraus `/etc/msmtprc`. Der Absender ist der Benutzername des Smarthosts, wenn er `@` enthält, sonst `backuppc@` und der Knotenname.

Siehe die [Smarthost-Dokumentation](https://nethserver.github.io/ns8-core/core/smarthost/) (auf Englisch) von NS8.
