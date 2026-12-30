# Architettura

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · **Italiano** · [Deutsch](../de/architecture.md)

Come funziona internamente ns8-backuppc. Per l'uso quotidiano del modulo, vedere la [guida per l'amministratore](admin-guide.md).

## Panoramica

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

Il modulo ha un pod, `backuppc`, con un container, `backuppc-app`. Il pod pubblica la porta 80 solo su `127.0.0.1:TCP_PORT`. Traefik è l'unico accesso. `TCP_PORT` è assegnato da NS8 (`org.nethserver.tcp-ports-demand=1`).

Il pod usa `slirp4netns` con `allow_host_loopback`. Aggiunge il nome `accountprovider` per `10.0.2.2`, che è il nodo visto dal pod.

## Immagini

`build-images.sh` produce due immagini:

- `ghcr.io/stephdl/backuppc`: l'immagine del modulo. Contiene `imageroot/` (azioni, unità, helper) e l'interfaccia compilata.
- `ghcr.io/stephdl/backuppc-app`: il container di BackupPC, costruito da `backuppc-app/Containerfile`.

L'immagine del modulo indica l'altra nella sua label `org.nethserver.images`. NS8 la memorizza come `BACKUPPC_APP_IMAGE` nell'ambiente del modulo.

L'immagine del container è costruita su Alpine 3.25. Uno stage di build compila BackupPC-XS 0.62 e rsync-bpc 3.1.3.3, e installa BackupPC 4.4.0 e `Net::FTP::AutoReconnect`. L'immagine finale non ha compilatori. Aggiunge Apache con `mod_authnz_ldap`, `msmtp`, `rsync`, il client OpenSSH, `smbclient`, `par2`, `rrdtool` e `s6-overlay`.

A BackupPC vengono applicate due patch:

- `0001-data-dumper.patch`: la correzione upstream per `Data::Dumper` in `configure.pl` e nella scrittura di `config.pl`.
- `0002-cgi-permission.patch`: amministratori e proprietari degli host corrispondono per nome esatto, senza distinguere maiuscole e minuscole. Upstream confrontava una sottostringa.

Prima di costruire l'immagine del modulo, `build-images.sh` esegue uno smoke test su un container nuovo. Vedere [Test](../../README.it.md#test).

## Container e servizi s6

Il container viene eseguito sotto s6-overlay (`/init`). Si avvia come root, per sistemare i proprietari dei volumi e avviare Apache. BackupPC e i worker di Apache vengono eseguiti come utente `backuppc` (uid e gid 1000).

Tre servizi s6:

- `init-backuppc` (oneshot): esegue `backuppc-init`. Prepara tutto, poi scrive `/run/backuppc-init.done`.
- `backuppc`: il demone di BackupPC, come `backuppc`. Attende `init-backuppc`.
- `httpd`: Apache in foreground. Anche questo attende `init-backuppc`.

Se `init-backuppc` fallisce, il container si ferma (`S6_BEHAVIOUR_IF_STAGE2_FAILS=2`). Non c'è un limite di tempo per l'attesa (`S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0`).

Cosa fa `backuppc-init`, in ordine:

1. Crea le cartelle e sistema il proprietario di `conf`, `logs` e `home`. Non percorre il pool `data`.
2. Elimina un `config.ple` obsoleto lasciato dalla vecchia immagine.
3. Imposta il fuso orario da `TZ`.
4. Crea `id_rsa` (4096 bit) e `id_ed25519` in `/home/backuppc/.ssh` se mancano.
5. Esegue `configure.pl` di BackupPC. A ogni avvio aggiorna `config.pl` nel volume `conf` quando la versione è cambiata.
6. Esegue `backuppc-set-admins`, che scrive `$Conf{CgiAdminUsers}`.
7. Imposta `$Conf{EMailAdminUserName}` da `ADMIN_EMAIL`, se non è vuoto. Con LDAP, imposta `$Conf{EMailUserDestDomain}` a `@` e il dominio, solo se era vuoto.
8. Scrive `/etc/msmtprc` dalle variabili `SMTP_*`.
9. Scrive il file di autenticazione incluso da Apache, `/etc/apache2/backuppc-auth.conf`: LDAP (`AuthLDAPURL` costruito dalle variabili `LDAP_*`) oppure un file `htpasswd` bcrypt per basic.

Apache serve BackupPC con `ScriptAlias /index.cgi` e `mod_cgi` in modalità prefork. I suoi log vanno su stdout e stderr, quindi finiscono nel journal.

Script di supporto nel container:

- `backuppc-set-conf NAME VALUE [--if-equal CURRENT]`: imposta una stringa di una riga in `config.pl`.
- `backuppc-set-admins`: calcola l'elenco degli amministratori. Ricorda i nomi che ha scritto in `/etc/backuppc/.managed-admins`, così distingue una modifica manuale dai propri nomi.

## Volumi

| Volume | Nel container | Contenuto | Nel backup del cluster |
|---|---|---|---|
| `data` | `/var/lib/backuppc` | Il pool di backup e i backup di ogni computer | solo con `BACKUP_POOL` |
| `conf` | `/etc/backuppc` | `config.pl`, `hosts`, `pc/*.pl`, `.managed-admins` | sì |
| `home` | `/home/backuppc` | `.ssh`: chiavi e `known_hosts` di BackupPC | sì |
| `logs` | `/www/logs` | Log di BackupPC | sì |

L'elenco dei volumi salvati è `imageroot/etc/state-include.conf`. Viene salvato anche il file di ambiente del modulo. `data` è in quell'elenco, quindi un ripristino monta sempre il volume del pool. `imageroot/etc/state-exclude.conf` lo esclude dal backup, a meno che `BACKUP_POOL` sia `True`. Vedere [Hook del backup del cluster](#hook-del-backup-del-cluster).

## Variabili d'ambiente

Il modulo conserva le impostazioni in `state/environment`. Le chiavi principali:

| Chiave | Impostata da | Significato |
|---|---|---|
| `TRAEFIK_HOST` | configure-module | Nome host dell'interfaccia web |
| `TRAEFIK_LETS_ENCRYPT` | configure-module | `True` o `False` |
| `TRAEFIK_HTTP2HTTPS` | configure-module | Sempre `True` |
| `LDAP_DOMAIN` | configure-module | Il dominio utenti, o `basic` |
| `AUTH_METHOD` | configure-module | `BASIC` o `LDAP` |
| `AUTH_USER` | configure-module | L'utente basic |
| `ADMIN_GROUP` | configure-module | Gruppo amministratori. Letto da `discover-ldap`, non passato al container |
| `ADMIN_EMAIL` | configure-module | Indirizzo per gli avvisi |
| `BACKUP_POOL` | configure-module | `True` include il volume `data` nel backup del cluster. Se manca, è disattivato. Non passata al container |
| `BACKUPPC_APP_IMAGE` | NS8 | Immagine del container |
| `TCP_PORT` | NS8 | Porta locale della rotta di Traefik |

La password basic non è nell'ambiente, che il core copia in Redis. `configure-module` la scrive in `state/secrets/auth.env` (`AUTH_PASS=...`, permessi 0600, directory 0700). `state-include.conf` elenca `state/secrets`, quindi il backup del cluster la contiene. Il ripristino e la clonazione riportano il file, poi `configure-module` lo legge.

Altri file in `state/`, scritti dagli helper: `smarthost.env`, `discovery_ldap.env` e `timezone.env`.

L'unità `backuppc-app.service` passa queste variabili al container: `AUTH_METHOD`, `AUTH_USER`, `LDAP_*`, `SMTP_*`, `BPC_ADMIN_USERS`, `ADMIN_EMAIL` e `TZ`. `AUTH_PASS` arriva da `--env-file=state/secrets/auth.env`. Un `ExecStartPre` crea un file vuoto quando manca, perché podman fallisce se il file env non esiste.

Le variabili `LDAP_*` provengono da `discover-ldap`: `LDAP_HOST`, `LDAP_BIND_DN`, `LDAP_BIND_PW`, `LDAP_BASE_DN`, `LDAP_ATTRIBUTE` e `LDAP_SCOPE`. Le variabili `SMTP_*` provengono da `discover-smarthost`.

## Unità systemd

Tutte le unità vengono eseguite nella sessione utente del modulo (`systemctl --user`).

| Unità | Ruolo |
|---|---|
| `backuppc.service` | Crea e avvia il pod. Ha `Requires` sull'unità dell'applicazione. |
| `backuppc-app.service` | Esegue il container, con `podman run`. Ha `BindsTo` sull'unità del pod. |
| `backuppc-admins.service` | Oneshot. Esegue `discover-ldap` e poi `refresh-admins`. Si salta se il container manca o la sua inizializzazione non è terminata. |
| `backuppc-admins.timer` | Avvia l'unità qui sopra ogni ora (`OnCalendar=hourly`, `Persistent=true`). Abilitato da `configure-module`. |

Prima che `backuppc-app.service` avvii il container, esegue `discover-smarthost` (un errore viene ignorato), `discover-ldap` e `expand-configuration`. Dopo l'avvio esegue `wait-startup`, che attende fino a 120 secondi `/run/backuppc-init.done`. L'unità ha `TimeoutStartSec=300`. Aggiunge la capability `NET_RAW`, così BackupPC può eseguire il ping.

## Azioni

| Azione | Cosa fa |
|---|---|
| `configure-module` | Controlla che il nome host sia libero in Traefik. Scrive l'ambiente. Collega il dominio utenti. Imposta la rotta Traefik (sempre con reindirizzamento HTTPS). Abilita e riavvia `backuppc.service`, abilita il timer degli amministratori. |
| `get-configuration` | Restituisce le impostazioni e l'elenco dei domini utenti. Non restituisce mai `auth_pass`. |
| `get-health` | Restituisce l'utilizzo del disco che contiene il volume `data`, sullo storage predefinito o su un volume aggiuntivo. `disk` contiene `total`, `used`, `free`, `percent` e `mount`. `mount` è il punto di montaggio del disco, come `/mnt/data`, solo per un volume su un disco aggiuntivo. È `null` per lo storage predefinito. È `null` quando il volume non si può leggere. `stopped_by_backup` è `true` finché il backup del cluster tiene fermo BackupPC. |
| `clone-module` | Esegue `configure-module` con le impostazioni dell'istanza di origine. |
| `restore-module` | Copia le impostazioni dall'ambiente salvato, poi esegue `configure-module`. |
| `destroy-module` | Elimina la rotta Traefik. |

L'input di `configure-module` viene verificato con `validate-input.json`. La risposta di `get-configuration` con `validate-output.json`.

`update-module.d/` viene eseguito a ogni aggiornamento:

- `05remove_old_image_env`: rimuove `DOCKER_BACKUPPC_IMAGE`.
- `07move_auth_pass`: sposta `AUTH_PASS` dall'ambiente a `state/secrets/auth.env`, poi lo rimuove dall'ambiente. Scrive prima il file, così un errore non fa mai perdere la password. Una seconda esecuzione non fa nulla.
- `10force_https`: imposta di nuovo la rotta Traefik, con il reindirizzamento HTTPS.
- `20restart`: riavvia i servizi e abilita il timer degli amministratori nelle vecchie installazioni.

## Hook del backup del cluster

Il core esegue `bin/module-dump-state` prima del backup del cluster, e `bin/module-cleanup-state` dopo un backup riuscito. Il core mantiene il lock `state/.module-backup.lock` per tutta la durata del backup. Legge `state-exclude.conf` dopo `module-dump-state`.

`module-dump-state` riscrive `state-exclude.conf` in base a `BACKUP_POOL`, a ogni backup. Un aggiornamento ripristina il file fornito, che esclude `data`, e il backup successivo lo riscrive. Con `BACKUP_POOL` disattivato, non ferma nulla. Con l'opzione attiva e `backuppc-app.service` attivo:

1. scrive il flag `$XDG_RUNTIME_DIR/backuppc-stopped-by-backup`. Non è in `state/`, che viene salvato,
2. avvia un'unità utente transitoria con `systemd-run --user --collect`. L'unità esegue `flock` sul lock del backup, poi `module-cleanup-state`. Il backup si interrompe se questa unità non si avvia, e nulla viene fermato,
3. ferma `backuppc-app.service` e `backuppc.service`.

`module-cleanup-state` avvia `backuppc.service` e `backuppc-app.service` se il flag esiste, poi rimuove il flag. Il core non lo esegue quando restic fallisce. Il lock viene rilasciato quando il backup termina, riuscito o no, quindi l'unità transitoria lo esegue a quel punto. Dopo un backup riuscito la seconda esecuzione non trova alcun flag e non fa nulla. Se BackupPC era già fermo, non viene scritto alcun flag e gli hook non lo avviano.

## Eventi

- `user-domain-changed`: se il dominio è quello del modulo, riavvia `backuppc.service`.
- `smarthost-changed`: riavvia i servizi del modulo, perché il container legge `SMTP_*` solo all'avvio.

## Discovery LDAP

`bin/discover-ldap` chiede all'account provider il dominio utenti `LDAP_DOMAIN`. Scrive `discovery_ldap.env` con il bind DN, la password, il base DN e l'host. L'host è sempre `ldap://10.0.2.2:PORT`, il proxy dell'account provider del nodo. L'attributo di accesso è `uid` per un dominio OpenLDAP e `sAMAccountName` per Active Directory.

Se il dominio non è disponibile, per esempio durante un ripristino, scrive un valore di ripiego che non punta da nessuna parte. L'evento `user-domain-changed` lo corregge quando il dominio torna disponibile.

Legge anche i membri di `ADMIN_GROUP` e li memorizza in `BPC_ADMIN_USERS`. Per le regole, vedere [Amministratori](admin-guide.md#amministratori). `refresh-admins` esegue poi `backuppc-set-admins` nel container in esecuzione, senza riavvio.

## Discovery dello smarthost

`bin/discover-smarthost` legge le impostazioni dello smarthost del cluster dalla replica Redis locale. Scrive `state/smarthost.env`: host, porta, utente, password, modalità TLS e verifica del certificato, e il nome del nodo per il dominio di posta. Il container genera `/etc/msmtprc` da questi valori. Il mittente è il nome utente dello smarthost quando contiene `@`, altrimenti `backuppc@` e il nome del nodo.

Vedere la [documentazione sullo smarthost](https://nethserver.github.io/ns8-core/core/smarthost/) di NS8.
