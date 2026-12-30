# Guida utente

[English](../user-guide.md) · [Français](../fr/user-guide.md) · [Español](../es/user-guide.md) · **Italiano** · [Deutsch](../de/user-guide.md)

Questa guida è per chi possiede un computer salvato da BackupPC. L'amministratore fornisce l'indirizzo del server, per esempio `https://backuppc.example.org`, e le credenziali di accesso.

BackupPC salva il computer da solo, negli orari scelti dall'amministratore. È anche possibile avviare un backup a mano, guardare i file salvati e recuperarli. Ognuno vede solo i propri computer. Nessun altro li vede, tranne gli amministratori.

## Accedere

Aprire l'indirizzo in un browser. Il browser chiede un nome utente e una password. Usare l'accesso di rete abituale, quello aziendale. Nel nome utente maiuscole e minuscole non contano.

Dopo l'accesso compare l'elenco dei propri computer. Se è vuoto, l'amministratore non ha ancora collegato il nome a un computer. Chiedere a lui.

## Vedere i propri computer

Selezionare un computer nell'elenco, in alto a sinistra. La pagina del computer dice `This PC is used by` e il proprio nome. Mostra:

- lo stato del computer, per esempio `Last status is state "idle" (done)`, oppure un backup in corso,
- la tabella **Backup Summary** (prospetto backup): il numero del backup, il tipo (`full` o `incr`), la data di avvio, la durata e l'età in giorni,
- la sezione **Xfer Error Summary** (prospetto errori trasferimento), con la colonna `#Xfer errs`,
- i link: `Browse backups` (naviga backup), `LOG file` (file log) e `Edit Config` (modifica configurazione).

![La pagina di un computer, come la vede il suo proprietario](../images/owner-host-summary.png)

Un backup **full** (completo) copia tutto. Un backup **incr** (incrementale) copia solo ciò che è cambiato dall'ultimo, quindi è più veloce. Entrambi permettono di ripristinare l'intero computer com'era quel giorno.

Il proprietario ha a disposizione i pulsanti **Start Incr Backup** (avvia backup incrementale), **Start Full Backup** (avvia backup completo) e **Stop/Dequeue Backup** (arresta/disaccoda backup), e i link `Browse backups`, `LOG file`, `LOG files` e `Edit Config` per il proprio computer. Le impostazioni del proprio computer si possono modificare con `Edit Config`. Le pagine del server riservate agli amministratori non sono accessibili: **Edit Hosts** (modifica hosts), **Admin Options** (opzioni di amministrazione), il `LOG file` del server e le code rispondono `Only privileged users can ...`.

Se si apre un computer di un altro, la pagina dice `Only privileged users can view information about host` e il nome del computer. Se non si possiede alcun computer, l'elenco degli host è vuoto.

## Avviare un backup a mano

1. Selezionare il computer.
2. Fare clic su **Start Full Backup**. Quando esiste un primo backup, è presente anche **Start Incr Backup**, per un backup rapido.
3. Una pagina chiede **Are you sure?** (sicuro?). Fare di nuovo clic su **Start Full Backup**, oppure su **Start Incr Backup** se si è scelto quello.
4. Riaprire la pagina dopo qualche minuto. Il computer deve essere acceso e raggiungibile.

La pagina mostra `Backup requested on` seguito dal computer, e il backup compare nell'elenco quando termina. Per fermarne uno, fare clic su **Stop/Dequeue Backup**.

## Sfogliare i backup

1. Selezionare il computer.
2. Fare clic su **Browse backups** (naviga backup).
3. Sotto **Select the backup you wish to view** (selezionare il backup che si desidera visualizzare), scegliere un backup. La pagina dice `You are browsing backup #0`.
4. Fare clic sulle cartelle per scendere nell'albero.

La pagina mostra i file com'erano il giorno del backup.

![Sfogliare un backup](../images/browse.png)

## Ripristinare i file

1. Sfogliare il backup come sopra.
2. Spuntare i file o le cartelle da ripristinare.
3. Fare clic su **Restore selected files** (ripristina file selezionati).
4. La pagina **Restore Options** (opzioni di ripristino) offre tre modi per recuperarli.

![La pagina di ripristino](../images/restore.png)

**Option 1, Direct Restore** (ripristino diretto). BackupPC riscrive i file sul computer. Indicare il computer, la condivisione e la cartella all'interno della condivisione, poi fare clic su **Start Restore** (avvio ripristino). Una pagina chiede **Are you sure?**: fare clic su **Restore** (ripristina). La pagina compila già il campo della cartella con la cartella comune dei file spuntati, per esempio `/skel` nell'immagine. Mantenere questo valore per ripristinare al posto originale: i file tornano nella cartella da cui provengono e sostituiscono i file con lo stesso nome. Per ripristinare altrove, cambiare la cartella. È relativa alla condivisione, quindi la condivisione `/home` con la cartella `/restored` scrive in `/home/restored`. Non svuotare il campo: i file finirebbero un livello più in alto, nel posto sbagliato. Il computer deve essere acceso.

**Option 2, Download Zip archive** (scaricamento archivio zip). Fare clic su **Download Zip File** (scarica file zip). Il browser salva un file zip, per esempio `restore_linux-pc1_2026-12-20.zip`. Estrarlo dove si vuole. Funziona anche se il computer è spento e non modifica mai i file.

**Option 3, Download Tar archive** (scaricamento archivio tar). La stessa cosa, con un file tar, tramite **Download Tar File** (scarica file tar).

In caso di dubbio, scaricare prima lo zip. È la scelta sicura.

Il proprietario vede tutte e tre le opzioni sui propri computer.

## Quando qualcosa va storto

- L'elenco dei backup mostra errori: aprire il link **XferLOG** (TransLOG) del backup e inviarlo all'amministratore.
- L'ultimo backup è vecchio: probabilmente il computer era spento negli orari dei backup. Avviarne uno a mano.
- Non compare nessun computer, o ne compaiono troppo pochi: chiedere all'amministratore di controllare il proprio nome nell'elenco degli host.
