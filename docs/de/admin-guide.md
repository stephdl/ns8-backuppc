# Administratorhandbuch

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · **Deutsch**

Dieses Handbuch ist für den NS8-Administrator, der das Modul betreibt und ihm Computer hinzufügt. Die tägliche Nutzung der Weboberfläche beschreibt das [Benutzerhandbuch](user-guide.md). Die interne Funktionsweise beschreibt die [Architektur](architecture.md).

## Installation

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

Die Ausgabe liefert den Namen der Instanz:

```json
{"module_id": "backuppc1", "image_name": "backuppc", "image_url": "ghcr.io/stephdl/backuppc:latest"}
```

Dieses Handbuch verwendet `backuppc1`. Das Modul benötigt Traefik auf dem Knoten. Es fordert das Recht an, eine Traefik-Route zu setzen und Benutzerdomänen zu lesen.

## Einstellungen

Öffnen Sie das Modul in der NS8-Oberfläche und dann **Einstellungen**. Dieselben Felder gibt es in der Aktion `configure-module`.

![Die Seite Einstellungen](../images/settings.png)

| Bezeichnung in den Einstellungen | API-Feld | Bedeutung |
|---|---|---|
| BackupPC-Hostname (FQDN) | `host` | Vollqualifizierter Name der Weboberfläche, zum Beispiel `backuppc.example.org`. Er muss einen Punkt enthalten. Die Aktion schlägt mit `domain_already_used_in_traefik` fehl, wenn eine andere Route ihn verwendet. |
| Request a Let's Encrypt certificate (Let's-Encrypt-Zertifikat anfordern) | `lets_encrypt` | `true` fordert ein Let's-Encrypt-Zertifikat an. Dafür ist ein öffentlicher Name nötig, der auf den Knoten zeigt. |
| BackupPC-Pool sichern | `backup_pool` | `true` nimmt das Volume `data` in die Cluster-Sicherung auf. Standardmäßig aus. Siehe [Cluster-Sicherung](#cluster-sicherung). Ein fehlender Schlüssel behält den gespeicherten Wert. |
| Eine Benutzerdomäne oder die Basisauthentifizierung wählen | `ldap_domain` | `basic` für einen lokalen Benutzer, oder der Name einer Benutzerdomäne für die LDAP-Anmeldung. |
| Benutzername | `auth_user` | Der Basic-Benutzer. Wird nur mit `basic` verwendet. |
| Passwort | `auth_pass` | Das Passwort des Basic-Benutzers. Wird nur mit `basic` verwendet. Im Basic-Modus behält ein leerer Wert das gespeicherte Passwort. |
| Administratorengruppe | `admin_group` | Eine Gruppe der Benutzerdomäne. Ihre Mitglieder sind BackupPC-Administratoren. Nur LDAP. |
| nicht auf der Seite | `admin_email` | Die Adresse, die die BackupPC-Benachrichtigungen erhält. |
| nicht auf der Seite | `http2https` | Wird ignoriert. Bleibt für alte API-Aufrufer erhalten. HTTP wird immer auf HTTPS umgeleitet. |

Einige Hinweise:

- `host`, `lets_encrypt`, `ldap_domain`, `auth_pass` und `auth_user` sind in der API erforderlich. Senden Sie im LDAP-Modus leere Zeichenfolgen für `auth_user` und `auth_pass`. Im Basic-Modus muss `auth_user` einen Wert enthalten. Auch `auth_pass` muss einen Wert enthalten, sofern nicht bereits ein Passwort gespeichert ist: Ein leeres `auth_pass` behält es.
- Bei einer neuen Installation wird ein fehlendes `admin_group` zu `domain admins`. Bei einer bestehenden Instanz behält ein fehlender Schlüssel den gespeicherten Wert. Eine leere Zeichenfolge bedeutet die bisherigen Administratoren, siehe [Administratoren](#administratoren).
- `admin_email` ist nicht auf der Seite Einstellungen. Setzen Sie den Wert über die API. Ein leerer Wert lässt `$Conf{EMailAdminUserName}` unverändert, er macht also eine früher gesetzte Adresse nicht rückgängig. Um zur Vorgabe zurückzukehren, setzen Sie `$Conf{EMailAdminUserName}` von Hand auf `backuppc`, mit `runagent -m backuppc1 podman exec backuppc-app backuppc-set-conf EMailAdminUserName backuppc`. Ein fehlender Schlüssel behält den gespeicherten Wert.
- Die Seite Einstellungen sendet nur `host`, `lets_encrypt`, `ldap_domain`, `auth_user`, `auth_pass`, `admin_group` und `backup_pool`. Sie zeigt das gespeicherte Passwort nie an, und ein leeres Feld behält es. Das Speichern ändert `admin_email` nie.

Beispiel mit einer LDAP-Benutzerdomäne:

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

Lesen Sie die Einstellungen wieder aus mit:

```sh
api-cli run get-configuration --agent module/backuppc1
```

Die Antwort führt in `user_domains_list` auch die wählbaren Benutzerdomänen auf. `auth_pass` gibt sie nie zurück.

Das Modul speichert `auth_pass` in `state/secrets/auth.env`, Modus 0600, nicht in der Modulumgebung und nicht in Redis. Die Cluster-Sicherung des Moduls enthält diese Datei, eine Wiederherstellung behält also das Basic-Passwort.

## Anmeldung: LDAP oder Basic

Apache verlangt eine Anmeldung, bevor BackupPC irgendetwas anzeigt. Es gibt keine anonyme Seite.

**LDAP.** Wählen Sie in `ldap_domain` eine Benutzerdomäne. Die Benutzer melden sich mit ihrem Benutzernamen und ihrem Domänenpasswort an. Der Benutzername ist die `uid` in einer OpenLDAP-Domäne und `sAMAccountName` in Active Directory. Nur Einträge der Klasse `person` können sich anmelden. Die Groß- und Kleinschreibung der Anmeldung spielt keine Rolle, BackupPC sieht den Namen so, wie er in LDAP gespeichert ist. Das Modul findet den LDAP-Server selbst, siehe [Erkennung](architecture.md#ldap-erkennung). Auf jede Änderung der Benutzerdomäne folgt ein Neustart der Moduldienste.

**Basic.** Wählen Sie `basic`. Ein Benutzer, festgelegt durch `auth_user` und `auth_pass`, meldet sich an. Das Passwort wird als bcrypt-Hash im Container gespeichert. Verwenden Sie Basic für einen kleinen Standort oder für einen ersten Test. Es gibt nur ein Konto, jeder Computer wird also von einem Administrator gesehen.

## Administratoren

Ein Administrator sieht alle Computer und die gesamte Konfiguration. Das Modul schreibt `$Conf{CgiAdminUsers}` bei jedem Start des Containers. Die Liste hängt von der Anmeldung ab:

- LDAP mit gesetztem `admin_group`: die Mitglieder dieser Gruppe und niemand sonst. Existiert die Gruppe nicht oder ist sie leer, bleibt nur `backuppc`.
- LDAP ohne `admin_group` (leer): der Wert `backuppc administrator`, wie in älteren Versionen. BackupPC liest ihn als zwei Namen, die Benutzer `backuppc` und `administrator` sind also Administratoren. Die Namen werden ohne Beachtung der Groß- und Kleinschreibung verglichen, das Active-Directory-Konto `Administrator` ist also ebenfalls Administrator. Setzen Sie `admin_group`, um das zu vermeiden.
- Basic: `backuppc` und `auth_user`.

Die Gruppenmitglieder werden beim Start des Dienstes und jede Stunde durch die Unit `backuppc-admins.timer` gelesen. Ein Neustart ist nicht nötig, laufende Backups laufen weiter. Um eine Änderung sofort anzuwenden:

```sh
runagent -m backuppc1 systemctl --user start backuppc-admins.service
```

Die Gruppe wird nach diesen Regeln gelesen:

- In OpenLDAP ist die Gruppe eine `posixGroup`, die über ihr `cn` gefunden wird. In Active Directory ist sie eine `group`, die über ihren `sAMAccountName` gefunden wird.
- In Active Directory werden verschachtelte Gruppen und Computer übersprungen.
- Ein Mitglied, dessen Name ein Leerzeichen enthält, wird übersprungen, mit einer Warnung im Journal. Die Liste wird an Leerzeichen getrennt, "John Smith" würde also "John" zum Administrator machen.
- Ist der LDAP-Server nicht erreichbar, bleibt die zuletzt bekannte Liste bestehen.

Namen werden ohne Beachtung der Groß- und Kleinschreibung verglichen, und nur ganze Namen stimmen überein. Im LDAP-Modus mit einer Gruppe werden manuelle Änderungen an `$Conf{CgiAdminUsers}` bei der nächsten Aktualisierung ersetzt. In den anderen Modi bleiben von Hand hinzugefügte Namen erhalten. Ein von Hand gesetzter Wert `*`, also alle, bleibt ebenfalls erhalten, außer wenn eine Gruppe verwendet wird.

## Rechte pro Computer

Ein Benutzer, der kein Administrator ist, sieht nur die Computer, die ihm gehören. Ein Computer hat in der BackupPC-Hostliste zwei Felder für die Zuordnung (**Edit Hosts** (Hosts ändern), nur Administratoren):

- `user`: der Besitzer. Ein Name.
- `moreUsers`: weitere Benutzer, durch Kommas getrennt. Sie erhalten dieselben Rechte wie der Besitzer.

Die Namen müssen mit dem Anmeldenamen übereinstimmen. Die Groß- und Kleinschreibung spielt keine Rolle. Das Modul wendet dafür einen Patch an, `doe` wird also nie mit `john.doe` verwechselt.

![Die Hostliste](../images/host-list.png)

## Benachrichtigungen und E-Mail

BackupPC sendet Benachrichtigungen an `$Conf{EMailAdminUserName}`, gesetzt durch `admin_email`. E-Mails über fehlende Backups sendet es an den Besitzer des Computers. Bei einer LDAP-Anmeldung wird `$Conf{EMailUserDestDomain}` zu `@` gefolgt von der Benutzerdomäne, aber nur, wenn der Wert leer war. Der Besitzer `alice` erhält seine E-Mail also an `alice@example.org`.

Der Container versendet E-Mails über `msmtp` mit dem Smarthost des Clusters. Das Modul liest den Smarthost bei jedem Start des Containers. Ändert sich der Smarthost, starten die Dienste innerhalb weniger Sekunden neu, und der Container erzeugt eine neue `/etc/msmtprc`. Der Absender ist der Benutzername des Smarthosts, wenn er wie eine Adresse aussieht. Andernfalls ist es `backuppc@` gefolgt vom Knotennamen. Der in BackupPC eingestellte Absender (`EMailFromUserName`) ändert daran nichts.

Testen Sie den E-Mail-Versand vom Knoten aus. Ersetzen Sie die Adresse durch ein Postfach, das Sie lesen können:

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app /usr/local/BackupPC/bin/BackupPC_sendEmail -u admin@example.org
```

Der Befehl gibt eine Zeile aus und endet mit 0:

```
Sending test email using /usr/sbin/sendmail -t -f backuppc
```

Er sagt Ihnen nicht, ob die E-Mail versendet wurde. Sehen Sie im Postfach oder im Log des Mailservers nach. Die E-Mail hat den Betreff `BackupPC test email`. Der Absender ist `backuppc@node1.example.org`, mit dem Knotennamen, weil der Smarthost keinen Benutzer hat. Das `-f backuppc` in der obigen Zeile wird von `msmtp` ersetzt. Ein Knoten des Clusters kann ohne Anmeldung über das NS8-Mail-Modul senden.

## Cluster-Sicherung

Das Modul ist Teil der NS8-Cluster-Sicherung. Sie sichert die Modulumgebung und drei Volumes: `conf`, `home` und `logs`. Sie sichert auch `data`, wenn **BackupPC-Pool sichern** eingeschaltet ist.

- `conf` enthält `config.pl`, die Hostliste und die Einstellungen pro Host.
- `home` enthält die SSH-Schlüssel von BackupPC. Die Computer, die ihnen vertrauen, funktionieren nach einer Wiederherstellung weiter.
- `logs` enthält die BackupPC-Logs.
- `data` enthält die Backups selbst, den Pool. Er wird standardmäßig nicht gesichert, weil er die Cluster-Sicherung viel zu groß machen kann.

Um den Pool zu sichern, schalten Sie in den Einstellungen **BackupPC-Pool sichern** ein, oder senden Sie `backup_pool: true` an `configure-module`. Die Option ist bei einer neuen Installation und nach einer Aktualisierung aus. Ist sie an, stoppt das Modul BackupPC zu Beginn jeder Cluster-Sicherung und startet es am Ende wieder. BackupPC startet auch dann wieder, wenn die Cluster-Sicherung fehlschlägt. Ein BackupPC-Backup, das in diesem Moment läuft, wird abgebrochen. BackupPC markiert es als unvollständig (partial) und führt es später erneut aus. Bei einem großen Pool bleibt BackupPC während der gesamten Cluster-Sicherung gestoppt. Haben Sie BackupPC selbst gestoppt, lässt die Cluster-Sicherung es gestoppt.

Eine Wiederherstellung bringt zurück:

- die Einstellungen: Hostname, Anmeldemodus, Basic-Benutzer und Passwort, Administratorengruppe und Benachrichtigungsadresse,
- die Hostliste und die Einstellungen jedes Computers,
- `config.pl` sowie die SSH-Schlüssel mit `known_hosts`. Ein Computer, der den alten Schlüsseln vertraute, akzeptiert das wiederhergestellte Modul ohne Änderung,
- den Pool und den Backup-Verlauf, nur wenn die Pool-Option beim Erstellen des Backups eingeschaltet war. Die Option ist nach der Wiederherstellung wieder an.

Ohne den Pool bringt eine Wiederherstellung den Backup-Verlauf nicht zurück. Der Pool beginnt leer, die Hostseiten zeigen `This PC has never been backed up!!` (Dieser Computer wurde nie gesichert!), und die Übersicht führt die Computer als Hosts ohne Backups auf. Die Seite eines Computers kann noch seine alte Statuszeile zeigen, zum Beispiel `idle (restore done)` mit einem alten Datum. Sie stammt aus der Statusdatei im Volume `logs`.

Wenn Sie auf einem Knoten wiederherstellen, auf dem die ursprüngliche Instanz noch läuft, hat die neue Instanz denselben Hostnamen. Dann antworten beide in Traefik darauf. Ändern Sie zuerst bei einer der beiden den Hostnamen in den Einstellungen, oder entfernen Sie das Original.

Schalten Sie die Pool-Option ein, oder sichern Sie das Volume `data` mit einem anderen Werkzeug, wenn Sie den Verlauf nach einem Verlust der Festplatte benötigen.

Eine Wiederherstellung, ein Klon und eine Verschiebung deaktivieren Let's Encrypt, weil das DNS möglicherweise noch auf den alten Knoten zeigt. Aktivieren Sie es in den Einstellungen wieder, wenn der Hostname auf den neuen Knoten zeigt.

## Aktualisierung

Aktualisieren Sie über das SoftwareCenter oder mit `update-module`. Die Aktualisierung:

- entfernt den alten Schlüssel `DOCKER_BACKUPPC_IMAGE` des früheren Images,
- schaltet die HTTPS-Umleitung ein, wenn eine alte Installation sie ausgeschaltet hatte,
- startet die Dienste neu,
- aktiviert die stündliche Aktualisierung der Administratoren bei Installationen, die sie nicht hatten.

Der erste Start einer neuen BackupPC-Version führt `configure.pl` aus, das `config.pl` im Volume `conf` neu schreibt. Es gibt keinen Weg zurück. Erstellen Sie ein Backup des Moduls, bevor Sie aktualisieren.

## Deinstallation

```sh
remove-module --no-preserve backuppc1
```

`--no-preserve` löscht auch die Volumes, die Backups gehen also verloren. Der Befehl entfernt auch die Traefik-Route.

## Einen Linux-Computer hinzufügen (rsync über SSH)

BackupPC meldet sich mit einem SSH-Schlüssel als `root` am Computer an und führt dann `rsync` aus. Root ist nötig, um jede Datei zu lesen und die Dateien mit ihren Besitzern wiederherzustellen.

In den Beispielen:

- ist die BackupPC-Instanz `backuppc1`,
- ist der Computer `linux-pc1`, mit der Adresse `192.0.2.10`,
- ist sein Besitzer `alice`.

**Bevor Sie beginnen.** Der Computer benötigt `sshd` und `rsync`, und der Knoten muss Port 22 des Computers erreichen. Die root-Anmeldung muss einen Schlüssel akzeptieren. Bei den meisten Distributionen ist das die Vorgabe (`PermitRootLogin prohibit-password`).

**1. Lesen Sie den öffentlichen Schlüssel von BackupPC.** Das Modul erzeugt beim ersten Start einen ed25519-Schlüssel und einen RSA-Schlüssel.

```sh
runagent -m backuppc1 podman exec backuppc-app cat /home/backuppc/.ssh/id_ed25519.pub
```

Die Antwort ist eine Zeile, etwa `ssh-ed25519 AAAAC3...example backuppc@backuppc`.

**2. Erlauben Sie den Schlüssel auf dem Computer.** Ersetzen Sie auf `linux-pc1` als root den Text durch die Zeile aus Schritt 1:

```sh
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo 'ssh-ed25519 AAAAC3...example backuppc@backuppc' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
```

**3. Testen Sie die Anmeldung von BackupPC aus.** BackupPC führt `ssh` als Benutzer `backuppc` aus. Dieser Schritt zeichnet auch den Hostschlüssel des Computers auf. Ohne ihn schlägt das erste Backup fehl.

```sh
runagent -m backuppc1 podman exec -ti -u backuppc backuppc-app ssh -o StrictHostKeyChecking=accept-new root@192.0.2.10 whoami
```

Die letzte Zeile der Antwort muss `root` sein, ohne Passwortabfrage. Davor sehen Sie `Warning: Permanently added '192.0.2.10' (ED25519) to the list of known hosts.` Bei einem alten `sshd` sehen Sie möglicherweise auch einige Zeilen, die mit `** WARNING: connection is not using a post-quantum key exchange algorithm` beginnen. Diese Meldungen sind normal. Das Backup funktioniert damit.

**4. Prüfen Sie, ob rsync auf dem Computer läuft.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app ssh root@192.0.2.10 rsync --version
```

Die erste Zeile zeigt die rsync-Version, zum Beispiel `rsync  version 3.2.7  protocol version 31`.

**5. Fügen Sie den Computer hinzu.** Melden Sie sich als Administrator bei BackupPC an. Klicken Sie auf **Edit Hosts** (Hosts ändern). Die Tabelle hat die Spalten `host`, `dhcp`, `user` und `moreUsers`. Klicken Sie auf **Add** (Hinzufügen) und füllen Sie aus:

- `host`: `linux-pc1`
- `dhcp`: nicht ankreuzen
- `user`: `alice`. Es muss ein existierender Anmeldename sein.
- `moreUsers`: leer

Klicken Sie auf **Save** (Speichern). Die Zeile `linux-pc1	0	alice` erscheint in `/etc/backuppc/hosts`.

**6. Legen Sie die Adresse und die Übertragung fest.** Wählen Sie `linux-pc1` in **Select a host...** (Computer auswählen...) und klicken Sie dann auf **Edit Config** (Konfiguration ändern). Die Seite hat vier Reiter: **Backup Settings** (Backupeinstellungen), **Email** (E-Mail), **Schedule** (Backupplan) und **Xfer**. Jede Einstellung hat ein Kästchen **Override** (Überschreiben). Kreuzen Sie es an, sonst gilt der Wert für diesen Computer nicht. Klicken Sie auf **Save**, bevor Sie zu einem anderen Reiter wechseln.

- Reiter **Xfer**, Abschnitt **Xfer Settings** (Xfer-Einstellungen): Kreuzen Sie **Override** bei `XferMethod` an und wählen Sie `rsync`. Die Vorgabe des Moduls ist `smb`, diese Änderung ist also nötig. Die Seite wird neu geladen und zeigt den Abschnitt **Rsync Settings** (Rsync-Einstellungen).
- Reiter **Xfer**, Abschnitt **Rsync Settings**: Kreuzen Sie **Override** bei `RsyncShareName` an. Die Vorgabe ist `/`. Ersetzen Sie sie durch den zu sichernden Ordner, zum Beispiel `/home`. Klicken Sie für weitere Ordner auf **Add**.
- Reiter **Backup Settings**, Abschnitt **Client Lookup** (Auflösen des Klienten): Kreuzen Sie **Override** bei `ClientNameAlias` an, klicken Sie auf **Add** und geben Sie `192.0.2.10` ein.

Die Einstellungen werden in `/etc/backuppc/pc/linux-pc1.pl` im Container gespeichert (Volume `conf`).

Wird der Name `linux-pc1` per DNS aufgelöst, ist `ClientNameAlias` nicht nötig. Setzen Sie den Wert trotzdem: Ein Name, der auf eine andere Adresse aufgelöst wird, führt das Backup an den falschen Ort.

**7. Führen Sie das erste vollständige Backup aus.** Wählen Sie `linux-pc1` und klicken Sie auf **Start Full Backup** (Starte vollständiges Backup). Eine Seite fragt **Are you sure?** (Sind Sie sicher?). Klicken Sie erneut auf **Start Full Backup**. Öffnen Sie die Hostseite nach einigen Minuten.

![Die Übersicht eines Computers](../images/host-summary.png)

Das Backup funktioniert, wenn die Hostseite `Last status is state "idle" (done)` zeigt und die Tabelle **Backup Summary** (Backupübersicht) eine Zeile vom Typ `full` mit `0` in der Spalte `#Xfer errs` enthält. Das `LOG file` des Computers enthält eine Zeile wie diese:

```
full backup 0 complete, 1049 files, 2304751549 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)
```

Das `XferLOG` hat in der Mitte die Zeile `Done: 0 errors, ...` und nahe dem Ende `DoneGen: 0 errors, ...`.

**Häufige Fehler.**

- `host not found`: Der Name wird vom Container aus nicht aufgelöst. Setzen Sie `ClientNameAlias` auf die IP-Adresse, oder korrigieren Sie das DNS des Knotens.
- `no ping response`: BackupPC pingt den Computer an, bevor es beginnt. Der Ping funktioniert standardmäßig vom Container aus. Erlauben Sie ICMP auf dem Computer, oder setzen Sie `PingCmd` für ihn auf `/bin/true`.
- `Permission denied (publickey)`: Der Schlüssel steht nicht in `/root/.ssh/authorized_keys`, oder `sshd` lehnt root ab. Prüfen Sie die Dateiberechtigungen aus Schritt 2 und `PermitRootLogin`.
- `Host key verification failed`: Schritt 3 wurde nicht ausgeführt, oder der Hostschlüssel des Computers hat sich geändert. Entfernen Sie die alte Zeile aus `/home/backuppc/.ssh/known_hosts` und führen Sie Schritt 3 erneut aus.
- `rsync: command not found`: Installieren Sie `rsync` auf dem Computer.
- Das Backup schlägt fehl oder speichert für eine Freigabe nichts: Ein Ordner aus `RsyncShareName` existiert auf dem Computer nicht oder ist falsch geschrieben. Prüfen Sie jeden Eintrag auf dem Computer und suchen Sie dann im `XferLOG` des fehlgeschlagenen Backups nach dem rsync-Fehler. Die BackupPC-Meldung für diesen Fall wurde nicht aufgezeichnet.
- Zeitüberschreitung oder `No route to host`: Eine Firewall blockiert Port 22 zwischen dem Knoten und dem Computer.

macOS funktioniert genauso, mit rsync über SSH. Schalten Sie **Remote Login** (Entfernte Anmeldung) in den Systemeinstellungen ein. BackupPC meldet sich als `root` an, und macOS lehnt root-SSH standardmäßig ab, root muss also den BackupPC-Schlüssel für SSH akzeptieren, wie in der Linux-Anleitung. Dies wurde nicht auf einem Mac ausgeführt.

## Einen Windows-Computer hinzufügen (SMB)

BackupPC liest die Dateien mit `smbclient` über die Windows-Dateifreigabe. Auf dem Computer muss keine Software installiert werden. Die Schritte wurden unter Windows 11 mit BackupPC 4.4.0 ausgeführt.

In den Beispielen ist der Computer `win-pc1`, mit der Adresse `192.0.2.20`, und sein Besitzer ist `alice`.

**1. Bereiten Sie Windows vor.** Erstellen Sie ein Konto für BackupPC, einen Ordner und eine Freigabe. Führen Sie dies in einer als Administrator geöffneten PowerShell aus:

```powershell
New-LocalUser -Name backuppc -Password (ConvertTo-SecureString '<password>' -AsPlainText -Force) -PasswordNeverExpires -AccountNeverExpires
New-Item -ItemType Directory C:\Users\Public\Documents\demo
New-SmbShare -Name demo -Path C:\Users\Public\Documents\demo -ReadAccess backuppc
icacls C:\Users\Public\Documents\demo /grant "backuppc:(OI)(CI)R"
```

Die letzte Zeile ist nötig. Das Recht auf der Freigabe reicht nicht: Ohne das Recht auf dem Ordner selbst bricht das Backup mit `NT_STATUS_ACCESS_DENIED` ab. Ein normales lokales Konto genügt, es muss kein Administrator sein.

Der Knoten muss Port 445 des Computers erreichen. In einem Windows-11-Netzwerkprofil vom Typ Public ist die Regel **File and Printer Sharing (restrictive) (SMB-In)** (Datei- und Druckerfreigabe) aktiv und antwortet einem Knoten im selben Subnetz. Ein Knoten in einem anderen Subnetz benötigt eine eigene Regel.

**2. Testen Sie die Freigabe von BackupPC aus.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app smbclient -L //192.0.2.20 -U backuppc
```

Geben Sie auf Nachfrage das Passwort ein. Die Freigabeliste muss `demo` zeigen:

```
	Sharename       Type      Comment
	---------       ----      -------
	ADMIN$          Disk      Remote Admin
	C$              Disk      Default share
	demo            Disk
	IPC$            IPC       Remote IPC
SMB1 disabled -- no workgroup available
```

Die letzte Zeile ist normal.

**3. Fügen Sie den Computer hinzu.** In BackupPC, **Edit Hosts**, **Add**: `host` `win-pc1`, `user` `alice`. **Save**.

**4. Legen Sie die Übertragung fest.** Wählen Sie `win-pc1` in **Select a host...**, dann **Edit Config**. Kreuzen Sie bei jeder Einstellung **Override** an und klicken Sie auf **Save**, bevor Sie den Reiter wechseln.

- Reiter **Xfer**, `XferMethod`: `smb`. Das ist bereits die Vorgabe des Moduls.
- Reiter **Xfer**, `SmbShareName`: Ersetzen Sie die Vorgabe `C$` durch `demo`.
- Reiter **Xfer**, `SmbShareUserName`: `backuppc`
- Reiter **Xfer**, `SmbSharePasswd`: das Passwort dieses Kontos
- Reiter **Backup Settings**, `ClientNameAlias`: `192.0.2.20`

**5. Führen Sie das erste vollständige Backup aus.** **Start Full Backup**, dann bestätigen. Prüfen Sie die Hostseite wie bei Linux. Das `LOG file` zeigt `full backup 0 complete, 3 files, ... 0 xferErrs (0 bad files, 0 bad shares, 0 other)`.

Ein fehlgeschlagener erster Versuch hinterlässt ein Backup vom Typ `partial`. Das ist normal. Der nächste Versuch verwendet es wieder.

**Häufige Fehler.** BackupPC zeigt sie im `LOG file` und im `XferLOG`, und der Hostzustand wird `idle (backup failed)`.

- `host not found`: Verwenden Sie `ClientNameAlias`. Ein Name kann über die Suchdomäne des Knotens auch auf eine falsche Adresse aufgelöst werden.
- `Got fatal error during xfer (session setup failed: NT_STATUS_LOGON_FAILURE)`: Der Benutzername oder das Passwort ist falsch.
- `Got fatal error during xfer (tree connect failed: NT_STATUS_BAD_NETWORK_NAME)`: Der Freigabename ist falsch. Lassen Sie die Freigaben mit Schritt 2 auflisten.
- `Got fatal error during xfer (NT_STATUS_ACCESS_DENIED listing \*)`: Das Konto hat kein Leserecht auf dem Ordner. Führen Sie die Zeile `icacls` aus Schritt 1 aus.
- `Got fatal error during xfer (No files dumped for share demo)`: Der Knoten erreicht Port 445 nicht, eine Firewall blockiert ihn. Schritt 2 zeigt die wahre Ursache: `Connection to 192.0.2.20 failed (Error NT_STATUS_IO_TIMEOUT)`.

## Einen Windows-Computer hinzufügen (rsyncd)

Auf dem Computer läuft ein rsync-Daemon. Er benötigt Software unter Windows, aber kein Windows-Konto zum Zeitpunkt des Backups. Die Schritte wurden unter Windows 11 mit BackupPC 4.4.0 und cygwin-rsyncd 3.2.3.1 ausgeführt.

In den Beispielen ist der Computer `win-pc2`, mit der Adresse `192.0.2.20`. Der Knoten hat die Adresse `192.0.2.10`. Der Besitzer ist `alice`.

**1. Installieren Sie den Daemon.** Verwenden Sie das Installationsprogramm des BackupPC-Projekts, [cygwin-rsyncd](https://github.com/backuppc/cygwin-rsyncd), Version 3.2.3.1. Die Datei ist `cygwin-rsyncd-3.2.3.1_installer.exe`. Sie ist nicht codesigniert, Windows SmartScreen warnt Sie daher, wenn Sie sie per Doppelklick starten. Zur Installation ohne Fenster, in einer als Administrator geöffneten PowerShell:

```powershell
Start-Process -FilePath .\cygwin-rsyncd-3.2.3.1_installer.exe -ArgumentList '/S' -Wait
Get-Service RsyncServer
```

Das Installationsprogramm legt die Dateien in `C:\rsyncd` ab und startet den Dienst `RsyncServer`, der automatisch startet. Es erstellt keine Firewall-Regel.

**2. Konfigurieren Sie den Daemon.** Die vom Installationsprogramm angelegte Datei `C:\rsyncd\rsyncd.conf` hat ein Modul `[cDrive]` mit `auth users = UUU` und `hosts allow = 192.1.1.100, 192.1.1.101`. Ersetzen Sie das Modul durch Ihr eigenes, zum Beispiel:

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

`hosts allow` muss die Adresse des Knotens enthalten. Andernfalls schlägt das Backup mit `@ERROR: access denied` fehl. `read only = true` genügt für Backups. Verwenden Sie `false`, wenn Sie Dateien auf diesen Computer wiederherstellen möchten.

Fügen Sie den Benutzer als Zeile `backup:<password>` zu `C:\rsyncd\rsyncd.secrets` hinzu. Die vom Installationsprogramm angelegte Datei enthält nur Kommentare. Starten Sie dann den Dienst neu:

```powershell
Restart-Service RsyncServer
```

**3. Öffnen Sie Port 873.** Der Firewall-Schritt ist nötig. Ohne ihn hängt das Backup und meldet keinen Fehler.

```powershell
New-NetFirewallRule -DisplayName 'rsyncd BackupPC' -Direction Inbound -Protocol TCP -LocalPort 873 -RemoteAddress 192.0.2.10 -Action Allow
```

**4. Fügen Sie den Computer hinzu.** In BackupPC, **Edit Hosts**, **Add**: `host` `win-pc2`, `user` `alice`. **Save**.

**5. Legen Sie die Übertragung fest.** Wählen Sie `win-pc2`, **Edit Config**. Kreuzen Sie bei jeder Einstellung **Override** an und klicken Sie auf **Save**, bevor Sie den Reiter wechseln.

- Reiter **Xfer**, `XferMethod`: `rsyncd`. Die Seite wird neu geladen und zeigt den Abschnitt **Rsyncd Settings** (Rsyncd-Einstellungen).
- Reiter **Xfer**, `RsyncShareName`: Ersetzen Sie die Vorgabe `/` durch `docs`.
- Reiter **Xfer**, `RsyncdUserName`: `backup`
- Reiter **Xfer**, `RsyncdPasswd`: das Passwort aus der Secrets-Datei
- Reiter **Backup Settings**, `ClientNameAlias`: `192.0.2.20`. Setzen Sie den Wert vor dem ersten Backup, sonst versucht BackupPC zuerst den Namen `win-pc2`.

`RsyncdClientPort` bleibt auf `873`.

**6. Führen Sie das erste vollständige Backup aus.** **Start Full Backup**, dann bestätigen. Das `LOG file` zeigt `full backup 0 complete, 3 files, 59 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)`. In `C:\rsyncd\rsyncd.log` sehen Sie `rsync allowed access on module docs from ... (192.0.2.10)`.

**Häufige Fehler.** Der Text nach `@ERROR` steht im `XferLOG`. Lesen Sie es mit `BackupPC_zcat`, als Benutzer `backuppc`.

- `host not found`: Verwenden Sie `ClientNameAlias`.
- `@ERROR: access denied to docs from ... (192.0.2.10)`, dann `rsync error: error starting client-server protocol (code 5)` und `Got fatal error during xfer (No files dumped for share docs)`: `hosts allow` in `rsyncd.conf` enthält die Adresse des Knotens nicht.
- `@ERROR: auth failed on module docs`: Der Benutzer oder das Passwort weicht von der Secrets-Datei ab.
- `@ERROR: Unknown module 'docz'`: `RsyncShareName` stimmt nicht mit dem Modulnamen in `rsyncd.conf` überein.
- Kein Fehler, und der Host bleibt bei `backup in progress`: Eine Firewall blockiert Port 873. rsync wartet bis zu 20 Stunden. Prüfen Sie vom Knoten aus mit `nc -zv 192.0.2.20 873` und stoppen Sie dann das Backup mit **Stop/Dequeue Backup**.

## Fehlerbehebung

Prüfen Sie die Dienste:

```sh
runagent -m backuppc1 systemctl --user status backuppc.service backuppc-app.service
```

Lesen Sie die Logs, als root auf dem Knoten. Apache und BackupPC schreiben in das Journal des Moduls:

```sh
journalctl -t backuppc1 -n 100
```

Öffnen Sie eine Shell im Container oder eine Shell als Modulbenutzer:

```sh
runagent -m backuppc1 podman exec -ti backuppc-app sh
runagent -m backuppc1
```

Häufige Probleme:

- **Die Seite antwortet mit 401 oder die Anmeldung wiederholt sich endlos.** Prüfen Sie im LDAP-Modus, ob die Benutzerdomäne erreichbar ist und ob der Benutzer ein Eintrag der Klasse `person` ist. Speichern Sie im Basic-Modus die Einstellungen erneut.
- **Ein Benutzer meldet sich an, sieht aber keinen Computer.** Der Anmeldename muss mit `user` oder `moreUsers` des Computers übereinstimmen. Prüfen Sie die Hostliste.
- **Ein Benutzer soll Administrator sein, ist es aber nicht.** Prüfen Sie `admin_group`, führen Sie dann `backuppc-admins.service` von Hand aus und suchen Sie im Journal nach `Group ... not found`.
- **Keine E-Mail.** Konfigurieren Sie den Smarthost des Clusters und führen Sie dann den obigen E-Mail-Test aus.
- **Der erste Start dauert eine Weile.** Der Container erzeugt einen RSA-Schlüssel mit 4096 bit und korrigiert die Besitzer der Volumes. Das Modul wartet darauf bis zu 120 Sekunden.
- **Das Speichern der Einstellungen schlägt mit `domain_already_used_in_traefik` fehl.** Eine andere Route verwendet den Namen. Wählen Sie einen anderen `host`.
