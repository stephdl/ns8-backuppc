# Benutzerhandbuch

[English](../user-guide.md) · [Français](../fr/user-guide.md) · [Español](../es/user-guide.md) · [Italiano](../it/user-guide.md) · **Deutsch**

Dieses Handbuch ist für die Person, der ein von BackupPC gesicherter Computer gehört. Ihr Administrator gibt Ihnen die Adresse des Servers, zum Beispiel `https://backuppc.example.org`, und Ihre Anmeldedaten.

BackupPC sichert Ihren Computer selbstständig, zu den vom Administrator gewählten Zeiten. Sie können ein Backup auch von Hand starten, Ihre gesicherten Dateien ansehen und sie zurückholen. Sie sehen nur Ihre eigenen Computer. Außer den Administratoren sieht sie niemand sonst.

## Anmelden

Öffnen Sie die Adresse in einem Browser. Der Browser fragt nach einem Benutzernamen und einem Passwort. Verwenden Sie Ihre gewohnte Netzwerkanmeldung, die Ihres Unternehmens. Die Groß- und Kleinschreibung spielt beim Benutzernamen keine Rolle.

Nach der Anmeldung sehen Sie die Liste Ihrer Computer. Ist sie leer, hat der Administrator Ihren Namen noch keinem Computer zugeordnet. Fragen Sie ihn.

## Ihre Computer ansehen

Wählen Sie oben links einen Computer in der Liste. Die Seite des Computers zeigt `This PC is used by` (Dieser Computer wird betreut von) und Ihren Namen. Sie zeigt:

- den Zustand des Computers, zum Beispiel `Last status is state "idle" (done)` (letzter Status: wartet, Backup durchgeführt), oder ein laufendes Backup,
- die Tabelle **Backup Summary** (Backupübersicht): die Nummer des Backups, den Typ (`full` oder `incr`), das Startdatum, die Dauer und das Alter in Tagen,
- die **Xfer Error Summary** (Xfer-Fehlerübersicht), mit der Spalte `#Xfer errs`,
- Links: `Browse backups`, `LOG file` und `Edit Config`.

![Die Seite eines Computers, wie sein Besitzer sie sieht](../images/owner-host-summary.png)

Ein **full**-Backup (vollständig) kopiert alles. Ein **incr**-Backup (inkrementell) kopiert nur, was sich seit dem letzten geändert hat, und ist deshalb schneller. Mit beiden können Sie den ganzen Computer so wiederherstellen, wie er an diesem Tag war.

Als Besitzer haben Sie die Schaltflächen **Start Incr Backup** (Starte inkrementelles Backup), **Start Full Backup** (Starte vollständiges Backup) und **Stop/Dequeue Backup** (Backup stoppen/aussetzen) sowie die Links `Browse backups` (Datensicherungen anzeigen), `LOG file` (LOG Datei), `LOG files` und `Edit Config` (Konfiguration ändern) für Ihren Computer. Die Einstellungen Ihres eigenen Computers können Sie mit `Edit Config` ändern. Die Serverseiten der Administratoren sind nicht für Sie: **Edit Hosts** (Hosts ändern), **Admin Options** (Admin Optionen), das `LOG file` des Servers und die Warteschlangen antworten mit `Only privileged users can ...`.

Wenn Sie einen Computer öffnen, der nicht Ihnen gehört, zeigt die Seite `Only privileged users can view information about host` und den Namen des Computers. Wenn Ihnen kein Computer gehört, ist die Hostliste leer.

## Ein Backup von Hand starten

1. Wählen Sie Ihren Computer.
2. Klicken Sie auf **Start Full Backup**. Sobald ein erstes Backup existiert, steht auch **Start Incr Backup** für ein schnelles Backup zur Verfügung.
3. Eine Seite fragt **Are you sure?** (Sind Sie sicher?). Klicken Sie erneut auf **Start Full Backup**, oder auf **Start Incr Backup**, wenn Sie dieses gewählt haben.
4. Öffnen Sie die Seite nach einigen Minuten erneut. Der Computer muss eingeschaltet und erreichbar sein.

Die Seite zeigt `Backup requested on` (Backup angefordert für) und Ihren Computer, und das Backup erscheint in der Liste, sobald es beendet ist. Um eines anzuhalten, klicken Sie auf **Stop/Dequeue Backup**.

## Ihre Backups durchsuchen

1. Wählen Sie Ihren Computer.
2. Klicken Sie auf **Browse backups**.
3. Wählen Sie unter **Select the backup you wish to view** (Wählen Sie die anzuzeigende Datensicherung) ein Backup. Die Seite zeigt `You are browsing backup #0`.
4. Klicken Sie auf die Ordner, um im Verzeichnisbaum nach unten zu gehen.

Die Seite zeigt die Dateien so, wie sie am Tag des Backups waren.

![Ein Backup durchsuchen](../images/browse.png)

## Dateien wiederherstellen

1. Durchsuchen Sie das Backup wie oben beschrieben.
2. Markieren Sie die wiederherzustellenden Dateien oder Ordner.
3. Klicken Sie auf **Restore selected files** (Selektion wiederherstellen).
4. Die Seite **Restore Options** (Wiederherstellungsoptionen) bietet drei Wege, sie zurückzubekommen.

![Die Seite zur Wiederherstellung](../images/restore.png)

**Option 1, Direct Restore** (Direkte Wiederherstellung). BackupPC schreibt die Dateien auf Ihren Computer zurück. Geben Sie den Computer, die Freigabe und den Ordner unterhalb der Freigabe an und klicken Sie dann auf **Start Restore** (Wiederherstellung starten). Eine Seite fragt **Are you sure?**: Klicken Sie auf **Restore** (Wiederherstellen). Die Seite trägt den Ordner für Sie ein, mit dem gemeinsamen Ordner der markierten Dateien, zum Beispiel `/skel` im Bild. Behalten Sie diesen Wert, um an Ort und Stelle wiederherzustellen: Die Dateien kehren in den Ordner zurück, aus dem sie stammen, und ersetzen Dateien mit demselben Namen. Um an einen anderen Ort wiederherzustellen, ändern Sie den Ordner. Er ist relativ zur Freigabe, die Freigabe `/home` mit dem Ordner `/restored` schreibt also nach `/home/restored`. Leeren Sie das Feld nicht: Die Dateien würden eine Ebene höher landen, am falschen Ort. Der Computer muss eingeschaltet sein.

**Option 2, Download Zip archive** (Download als Zip Archiv). Klicken Sie auf **Download Zip File** (Zip Datei downloaden). Ihr Browser speichert eine Zip-Datei, zum Beispiel `restore_linux-pc1_2026-12-20.zip`. Entpacken Sie sie, wo Sie möchten. Das funktioniert auch bei ausgeschaltetem Computer und ändert nie Ihre Dateien.

**Option 3, Download Tar archive** (Download als Tar Archiv). Dasselbe als Tar-Datei, mit **Download Tar File** (Tar Datei downloaden).

Wenn Sie unsicher sind, laden Sie zuerst die Zip-Datei herunter. Das ist die sichere Wahl.

Als Besitzer sehen Sie auf Ihren eigenen Computern alle drei Optionen.

## Wenn etwas schiefgeht

- Die Backup-Liste zeigt Fehler: Öffnen Sie den Link **XferLOG** des Backups und senden Sie es an Ihren Administrator.
- Das letzte Backup ist alt: Der Computer war zu den Backup-Zeiten wahrscheinlich ausgeschaltet. Starten Sie eines von Hand.
- Sie sehen keinen oder zu wenige Computer: Bitten Sie den Administrator, Ihren Namen in der Hostliste zu prüfen.
