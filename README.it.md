# ns8-backuppc

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · **Italiano** · [Deutsch](README.de.md)

Un server [BackupPC](https://backuppc.github.io/backuppc/) per [NethServer 8](https://github.com/NethServer/ns8-core).
BackupPC esegue il backup dei computer Linux, Windows e macOS attraverso la rete, con rsync su SSH, SMB o rsyncd.
Salva ogni file una sola volta, lo comprime e offre un'interfaccia web per sfogliare e ripristinare.
Il modulo esegue BackupPC 4.4.0 in un container, dietro Traefik. Gli utenti accedono con un dominio utenti LDAP, oppure con un unico utente basic.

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

È BackupPC a prelevare i dati. I computer non inviano nulla, devono solo accettare il server.
Ogni computer ha un proprietario. Il proprietario accede e vede solo i propri computer.

## Documentazione

- [Guida per l'amministratore](docs/it/admin-guide.md): installazione, Impostazioni, accessi e amministratori, avvisi, backup del cluster, aggiornamento, risoluzione dei problemi e come aggiungere computer Linux e Windows.
- [Guida utente](docs/it/user-guide.md): per il proprietario di un computer. Accedere, avviare un backup, sfogliare, ripristinare.
- [Architettura](docs/it/architecture.md): container, volumi, variabili, unità systemd, azioni e discovery.

## Avvio rapido

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

L'output restituisce il nome dell'istanza, per esempio `backuppc1`. Compilare poi la pagina Impostazioni, oppure eseguire:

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

Let's Encrypt richiede per `host` un nome di dominio pubblico, che punti al nodo. Impostare `lets_encrypt` a `true` solo in questo caso.
HTTP viene sempre reindirizzato a HTTPS.

Aprire `https://backuppc.example.org` e accedere. Aggiungere poi il primo computer. Vedere [Aggiungere un computer Linux](docs/it/admin-guide.md#aggiungere-un-computer-linux-rsync-su-ssh).

![La pagina Impostazioni del modulo](docs/images/settings.png)

## Limiti noti

- Il volume `data`, che contiene i backup veri e propri, non è incluso nel backup del cluster. Un ripristino recupera le impostazioni e l'elenco degli host, non lo storico dei backup.
- Il primo avvio di una nuova versione di BackupPC riscrive `config.pl` e non è possibile tornare indietro. Eseguire il backup del modulo prima di un aggiornamento.
- Il modulo scrive l'elenco degli amministratori a ogni avvio. Non modificare `$Conf{CgiAdminUsers}` nell'interfaccia di BackupPC.
- Le pagine dell'interfaccia web di BackupPC provengono da BackupPC. Il modulo non le traduce.
- Le procedure per Windows della guida per l'amministratore sono state eseguite su Windows 11 con BackupPC 4.4.0 e cygwin-rsyncd 3.2.3.1. Altre versioni di Windows possono comportarsi diversamente.

## Test

I test Robot Framework in [tests/](tests/) vengono eseguiti su un nodo NS8 appena installato. Il runner si trova in `ns8-github-actions`, condiviso da tutti i moduli. Installarlo una volta:

    curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
    install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin

Poi, da questa directory:

    run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/backuppc:latest

Aggiungere `RUN_UI_TESTS=true` per eseguire anche i casi con il tag `ui`. Questi salvano le schermate delle pagine del modulo in cluster-admin in `tests/outputs/browser/screenshot/`.

`build-images.sh` esegue anche uno smoke test con podman prima di costruire l'immagine del modulo. Avvia il container e controlla l'accesso, l'elenco degli amministratori, la configurazione della posta, il riavvio dopo un kill e un backup e ripristino locale con checksum. Un controllo fallito interrompe la build.

## Traduzioni

L'interfaccia è tradotta in inglese, francese, italiano, tedesco, spagnolo, portoghese,
portoghese brasiliano, basco e arabo, in `ui/public/i18n/<lang>/translation.json`. Questo
README e le pagine di `docs/` sono tradotti in francese, spagnolo, italiano e tedesco, in
`README.<lang>.md` e `docs/<lang>/`.
