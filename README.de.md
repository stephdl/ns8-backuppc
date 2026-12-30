# ns8-backuppc

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · **Deutsch**

Ein [BackupPC](https://backuppc.github.io/backuppc/)-Server für [NethServer 8](https://github.com/NethServer/ns8-core).
BackupPC sichert Ihre Linux-, Windows- und macOS-Computer über das Netzwerk, mit rsync über SSH, SMB oder rsyncd.
Es speichert jede Datei nur einmal, komprimiert sie und bietet eine Weboberfläche zum Durchsuchen und Wiederherstellen.
Das Modul führt BackupPC 4.4.0 in einem Container hinter Traefik aus. Die Benutzer melden sich mit einer LDAP-Benutzerdomäne oder mit einem einzelnen Basic-Benutzer an.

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

BackupPC holt die Daten ab. Die Computer senden nichts von sich aus, sie müssen nur den Server akzeptieren.
Jeder Computer hat einen Besitzer. Der Besitzer meldet sich an und sieht nur seine eigenen Computer.

## Dokumentation

- [Administratorhandbuch](docs/de/admin-guide.md): Installation, Einstellungen, Anmeldungen und Administratoren, Benachrichtigungen, Cluster-Sicherung, Aktualisierung, Fehlerbehebung und das Hinzufügen von Linux- und Windows-Computern.
- [Benutzerhandbuch](docs/de/user-guide.md): für den Besitzer eines Computers. Anmelden, ein Backup starten, durchsuchen, wiederherstellen.
- [Architektur](docs/de/architecture.md): Container, Volumes, Variablen, systemd-Units, Aktionen und Erkennung.

## Schnellstart

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

Die Ausgabe liefert den Namen der Instanz, zum Beispiel `backuppc1`. Füllen Sie dann die Seite Einstellungen aus, oder führen Sie Folgendes aus:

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

Let's Encrypt benötigt für `host` einen öffentlichen Domainnamen, der auf den Knoten zeigt. Setzen Sie `lets_encrypt` nur dann auf `true`.
HTTP wird immer auf HTTPS umgeleitet.

Öffnen Sie `https://backuppc.example.org` und melden Sie sich an. Fügen Sie dann Ihren ersten Computer hinzu. Siehe [Einen Linux-Computer hinzufügen](docs/de/admin-guide.md#einen-linux-computer-hinzufügen-rsync-über-ssh).

![Die Seite Einstellungen des Moduls](docs/images/settings.png)

## Bekannte Einschränkungen

- Das Volume `data`, das die Backups selbst enthält, ist nicht Teil der Cluster-Sicherung. Eine Wiederherstellung bringt die Einstellungen und die Hostliste zurück, nicht den Backup-Verlauf.
- Der erste Start einer neuen BackupPC-Version schreibt `config.pl` neu, und es gibt keinen Weg zurück. Sichern Sie das Modul vor einer Aktualisierung.
- Das Modul schreibt die Administratorenliste bei jedem Start. Bearbeiten Sie `$Conf{CgiAdminUsers}` nicht in der BackupPC-Oberfläche.
- Die Seiten der BackupPC-Weboberfläche stammen von BackupPC. Das Modul übersetzt sie nicht.
- Die Windows-Anleitungen des Administratorhandbuchs wurden unter Windows 11 mit BackupPC 4.4.0 und cygwin-rsyncd 3.2.3.1 ausgeführt. Andere Windows-Versionen können abweichen.

## Tests

Die Robot-Framework-Tests in [tests/](tests/) laufen auf einem frischen NS8-Knoten. Der Runner liegt in `ns8-github-actions` und wird von allen Modulen gemeinsam genutzt. Installieren Sie ihn einmalig:

    curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
    install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin

Führen Sie dann aus diesem Verzeichnis Folgendes aus:

    run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/backuppc:latest

Fügen Sie `RUN_UI_TESTS=true` hinzu, um auch die mit `ui` markierten Testfälle auszuführen. Sie erstellen Aufnahmen der Modulseiten von cluster-admin in `tests/outputs/browser/screenshot/`.

`build-images.sh` führt außerdem einen Smoke-Test mit podman aus, bevor es das Modul-Image baut. Er startet den Container und prüft die Anmeldung, die Administratorenliste, die E-Mail-Einrichtung, einen Neustart nach einem Kill sowie ein lokales Backup mit Wiederherstellung und Prüfsumme. Eine fehlgeschlagene Prüfung bricht den Build ab.

## Übersetzungen

Die Benutzeroberfläche ist ins Englische, Französische, Italienische, Deutsche, Spanische,
Portugiesische, brasilianische Portugiesisch, Baskische und Arabische übersetzt, in
`ui/public/i18n/<lang>/translation.json`. Diese README und die Seiten in `docs/` sind ins
Französische, Spanische, Italienische und Deutsche übersetzt, in `README.<lang>.md` und
`docs/<lang>/`.
