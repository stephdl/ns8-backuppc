# Guida per l'amministratore

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · **Italiano** · [Deutsch](../de/admin-guide.md)

Questa guida è per l'amministratore NS8 che gestisce il modulo e vi aggiunge i computer. Per l'uso quotidiano dell'interfaccia web, vedere la [guida utente](user-guide.md). Per il funzionamento interno, vedere l'[architettura](architecture.md).

## Installazione

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

L'output restituisce il nome dell'istanza:

```json
{"module_id": "backuppc1", "image_name": "backuppc", "image_url": "ghcr.io/stephdl/backuppc:latest"}
```

Questa guida usa `backuppc1`. Il modulo richiede Traefik sul nodo. Chiede il diritto di impostare una rotta Traefik e di leggere i domini utenti.

## Impostazioni

Aprire il modulo nell'interfaccia NS8, poi **Impostazioni**. Gli stessi campi esistono nell'azione `configure-module`.

![La pagina Impostazioni](../images/settings.png)

| Etichetta in Impostazioni | Campo API | Significato |
|---|---|---|
| Nome host di BackupPC (FQDN) | `host` | Nome completo dell'interfaccia web, per esempio `backuppc.example.org`. Deve contenere un punto. L'azione fallisce con `domain_already_used_in_traefik` se un'altra rotta lo usa. |
| Richiedi un certificato Let's Encrypt | `lets_encrypt` | `true` richiede un certificato Let's Encrypt. Serve un nome pubblico che punti al nodo. |
| Esegui il backup del pool di BackupPC | `backup_pool` | `true` aggiunge il volume `data` al backup del cluster. Disattivato per impostazione predefinita. Vedere [Backup del cluster](#backup-del-cluster). Se la chiave manca, resta il valore salvato. |
| Scegli un dominio utenti o l'autenticazione di base | `ldap_domain` | `basic` per un solo utente locale, oppure il nome di un dominio utenti per l'accesso LDAP. |
| Nome utente | `auth_user` | L'utente basic. Usato solo con `basic`. |
| Password | `auth_pass` | La password dell'utente basic. Usata solo con `basic`. In modalità basic, un valore vuoto mantiene la password salvata. |
| Gruppo degli amministratori | `admin_group` | Un gruppo del dominio utenti. I suoi membri sono amministratori di BackupPC. Solo LDAP. |
| non presente nella pagina | `admin_email` | L'indirizzo che riceve gli avvisi di BackupPC. |
| non presente nella pagina | `http2https` | Ignorato. Mantenuto per i vecchi client dell'API. HTTP viene sempre reindirizzato a HTTPS. |

Alcuni punti:

- `host`, `lets_encrypt`, `ldap_domain`, `auth_pass` e `auth_user` sono richiesti dall'API. In modalità LDAP, inviare stringhe vuote per `auth_user` e `auth_pass`. In modalità basic, `auth_user` deve contenere un valore. Anche `auth_pass` deve contenere un valore, a meno che una password sia già salvata: un `auth_pass` vuoto la mantiene.
- In una nuova installazione, un `admin_group` assente diventa `domain admins`. In un'istanza esistente, una chiave assente mantiene il valore salvato. Una stringa vuota indica gli amministratori legacy, vedere [Amministratori](#amministratori).
- `admin_email` non è nella pagina Impostazioni. Impostarlo con l'API. Un valore vuoto lascia `$Conf{EMailAdminUserName}` com'è, quindi non annulla un indirizzo impostato in precedenza. Per tornare al valore predefinito, impostare a mano `$Conf{EMailAdminUserName}` a `backuppc`, con `runagent -m backuppc1 podman exec backuppc-app backuppc-set-conf EMailAdminUserName backuppc`. Se la chiave manca, resta il valore salvato.
- La pagina Impostazioni invia solo `host`, `lets_encrypt`, `ldap_domain`, `auth_user`, `auth_pass`, `admin_group` e `backup_pool`. Non mostra mai la password salvata, e un campo vuoto la mantiene. Salvare la pagina non modifica mai `admin_email`.

Esempio con un dominio utenti LDAP:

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

Rileggere le impostazioni con:

```sh
api-cli run get-configuration --agent module/backuppc1
```

La risposta elenca anche i domini utenti selezionabili, in `user_domains_list`. Non restituisce mai `auth_pass`.

Il modulo conserva `auth_pass` in `state/secrets/auth.env`, con permessi 0600, non nell'ambiente del modulo né in Redis. Il backup del cluster del modulo contiene questo file, quindi un ripristino mantiene la password basic.

## Accesso: LDAP o basic

Apache richiede l'accesso prima che BackupPC mostri qualsiasi cosa. Non esiste una pagina anonima.

**LDAP.** Scegliere un dominio utenti in `ldap_domain`. Gli utenti accedono con il proprio nome utente e la password del dominio. Il nome utente è lo `uid` in un dominio OpenLDAP e il `sAMAccountName` in Active Directory. Possono accedere solo le voci di classe `person`. Maiuscole e minuscole nel login non contano, BackupPC vede il nome come è memorizzato in LDAP. Il modulo trova il server LDAP da solo, vedere [discovery](architecture.md#discovery-ldap). Ogni modifica del dominio utenti è seguita da un riavvio dei servizi del modulo.

**Basic.** Scegliere `basic`. Accede un solo utente, definito da `auth_user` e `auth_pass`. La password è memorizzata nel container come hash bcrypt. Usare basic per un piccolo sito, o per una prima prova. Ha un solo account, quindi ogni computer è visto da un amministratore.

## Amministratori

Un amministratore vede tutti i computer e l'intera configurazione. Il modulo scrive `$Conf{CgiAdminUsers}` a ogni avvio del container. L'elenco dipende dal tipo di accesso:

- LDAP con `admin_group` impostato: i membri di quel gruppo e nessun altro. Se il gruppo non esiste o è vuoto, resta solo `backuppc`.
- LDAP senza `admin_group` (vuoto): il valore `backuppc administrator`, come nelle versioni precedenti. BackupPC lo legge come due nomi, quindi gli utenti `backuppc` e `administrator` sono amministratori. I nomi vengono confrontati senza distinguere maiuscole e minuscole, quindi anche l'account `Administrator` di Active Directory è amministratore. Impostare `admin_group` per evitarlo.
- Basic: `backuppc` e `auth_user`.

I membri del gruppo vengono letti all'avvio del servizio, e ogni ora dall'unità `backuppc-admins.timer`. Non serve alcun riavvio, i backup in corso continuano. Per applicare subito una modifica:

```sh
runagent -m backuppc1 systemctl --user start backuppc-admins.service
```

Il gruppo viene letto con queste regole:

- In OpenLDAP il gruppo è un `posixGroup` cercato tramite il suo `cn`. In Active Directory è un `group` cercato tramite il suo `sAMAccountName`.
- In Active Directory, i gruppi annidati e i computer vengono ignorati.
- Un membro il cui nome contiene uno spazio viene ignorato, con un avviso nel journal. L'elenco è suddiviso sugli spazi, quindi "John Smith" renderebbe "John" un amministratore.
- Se il server LDAP non è raggiungibile, resta l'ultimo elenco noto.

I nomi vengono confrontati senza distinguere maiuscole e minuscole, e corrispondono solo i nomi interi. In modalità LDAP con un gruppo, le modifiche manuali a `$Conf{CgiAdminUsers}` vengono sostituite al successivo aggiornamento. Nelle altre modalità, i nomi aggiunti a mano restano. Anche un valore `*` impostato a mano, che significa tutti, resta, tranne quando è in uso un gruppo.

## Diritti per computer

Un utente che non è amministratore vede solo i computer che possiede. Ogni computer ha due campi di proprietà nell'elenco host di BackupPC (**Edit Hosts**, modifica hosts, solo amministratori):

- `user`: il proprietario. Un solo nome.
- `moreUsers`: altri utenti, separati da virgole. Ottengono gli stessi diritti del proprietario.

I nomi devono corrispondere al nome di accesso. Maiuscole e minuscole non contano. Il modulo applica una patch a questo scopo, così `doe` non viene mai scambiato per `john.doe`.

![L'elenco degli host](../images/host-list.png)

## Avvisi e posta

BackupPC invia gli avvisi a `$Conf{EMailAdminUserName}`, impostato da `admin_email`. Invia le email sui backup mancanti al proprietario del computer. Con un accesso LDAP, `$Conf{EMailUserDestDomain}` diventa `@` seguito dal dominio utenti, ma solo se era vuoto. Quindi il proprietario `alice` riceve la posta a `alice@example.org`.

Il container invia la posta tramite `msmtp`, con lo smarthost del cluster. Il modulo legge lo smarthost a ogni avvio del container. Quando lo smarthost cambia, i servizi si riavviano entro pochi secondi e il container genera un nuovo `/etc/msmtprc`. Il mittente è il nome utente dello smarthost, se ha l'aspetto di un indirizzo. Altrimenti è `backuppc@` seguito dal nome del nodo. Il mittente impostato in BackupPC (`EMailFromUserName`) non cambia questo comportamento.

Provare la posta dal nodo. Sostituire l'indirizzo con una casella che si può leggere:

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app /usr/local/BackupPC/bin/BackupPC_sendEmail -u admin@example.org
```

Il comando stampa una riga ed esce con 0:

```
Sending test email using /usr/sbin/sendmail -t -f backuppc
```

Non dice se l'email è partita. Controllare la casella di posta, o il log del server di posta. L'email ha come oggetto `BackupPC test email`. Il mittente è `backuppc@node1.example.org`, con il nome del nodo, perché lo smarthost non ha un utente. Il `-f backuppc` della riga qui sopra viene sostituito da `msmtp`. Un nodo del cluster può inviare tramite il modulo di posta NS8 senza autenticazione.

## Backup del cluster

Il modulo fa parte del backup del cluster NS8. Salva l'ambiente del modulo e tre volumi: `conf`, `home` e `logs`. Salva anche `data` quando **Esegui il backup del pool di BackupPC** è attivo.

- `conf` contiene `config.pl`, l'elenco degli host e le impostazioni di ogni host.
- `home` contiene le chiavi SSH di BackupPC. I computer che le considerano attendibili continuano a funzionare dopo un ripristino.
- `logs` contiene i log di BackupPC.
- `data` contiene i backup veri e propri, il pool. Non viene salvato per impostazione predefinita, perché può rendere il backup del cluster troppo grande.

Per salvare il pool, attivare **Esegui il backup del pool di BackupPC** nelle Impostazioni, oppure inviare `backup_pool: true` a `configure-module`. È disattivato in una nuova installazione e dopo un aggiornamento. Quando è attivo, il modulo ferma BackupPC all'inizio di ogni backup del cluster e lo riavvia alla fine. BackupPC riparte anche se il backup del cluster fallisce. Un backup di BackupPC in esecuzione in quel momento viene interrotto. BackupPC lo segna come parziale e lo riesegue più tardi. Con un pool grande, BackupPC resta fermo per tutta la durata del backup del cluster. Se BackupPC è stato fermato manualmente, il backup del cluster lo lascia fermo.

Un ripristino recupera:

- le impostazioni: nome host, modalità di accesso, utente e password basic, gruppo amministratori e indirizzo per gli avvisi,
- l'elenco degli host e le impostazioni di ogni computer,
- `config.pl` e le chiavi SSH con `known_hosts`. Un computer che considerava attendibili le vecchie chiavi accetta il modulo ripristinato senza modifiche,
- il pool e lo storico dei backup, solo se l'opzione del pool era attiva quando è stato eseguito il backup. Dopo il ripristino l'opzione è di nuovo attiva.

Senza il pool, un ripristino non recupera lo storico dei backup. Il pool parte vuoto, le pagine degli host dicono `This PC has never been backed up!!` e il riepilogo elenca i computer come host senza backup. La pagina di un computer può ancora mostrare la vecchia riga di stato, per esempio `idle (restore done)` con una data vecchia. Deriva dal file di stato nel volume `logs`.

Se si ripristina su un nodo in cui l'istanza originale è ancora in esecuzione, la nuova istanza ha lo stesso nome host. Entrambe rispondono quindi per quel nome in Traefik. Cambiare prima il nome host di una delle due nelle Impostazioni, oppure rimuovere l'originale.

Attivare l'opzione del pool, o salvare il volume `data` con un altro strumento, se serve lo storico dopo la perdita del disco.

Un ripristino, una clonazione e uno spostamento disattivano Let's Encrypt, perché il DNS potrebbe puntare ancora al vecchio nodo. Riattivarlo nelle Impostazioni quando il nome host punta a quello nuovo.

## Aggiornamento

Aggiornare dal Software center, oppure con `update-module`. L'aggiornamento:

- rimuove la vecchia chiave `DOCKER_BACKUPPC_IMAGE` della vecchia immagine,
- attiva il reindirizzamento HTTPS quando una vecchia installazione lo aveva disattivato,
- riavvia i servizi,
- abilita l'aggiornamento orario degli amministratori nelle installazioni che non lo avevano.

Il primo avvio di una nuova versione di BackupPC esegue `configure.pl`, che riscrive `config.pl` nel volume `conf`. Non è possibile tornare indietro. Eseguire un backup del modulo prima di aggiornare.

## Disinstallazione

```sh
remove-module --no-preserve backuppc1
```

`--no-preserve` elimina anche i volumi, quindi i backup vanno persi. Il comando rimuove anche la rotta Traefik.

## Aggiungere un computer Linux (rsync su SSH)

BackupPC accede al computer come `root` con una chiave SSH, poi esegue `rsync`. Root serve per leggere tutti i file e per ripristinarli con i rispettivi proprietari.

Negli esempi:

- l'istanza di BackupPC è `backuppc1`,
- il computer è `linux-pc1`, con indirizzo `192.0.2.10`,
- il suo proprietario è `alice`.

**Prima di iniziare.** Il computer deve avere `sshd` e `rsync`, e il nodo deve raggiungere la porta 22 del computer. L'accesso root deve accettare una chiave. Sulla maggior parte delle distribuzioni è l'impostazione predefinita (`PermitRootLogin prohibit-password`).

**1. Leggere la chiave pubblica di BackupPC.** Il modulo crea una chiave ed25519 e una chiave RSA al primo avvio.

```sh
runagent -m backuppc1 podman exec backuppc-app cat /home/backuppc/.ssh/id_ed25519.pub
```

La risposta è una sola riga, del tipo `ssh-ed25519 AAAAC3...example backuppc@backuppc`.

**2. Autorizzare la chiave sul computer.** Su `linux-pc1`, come root, sostituire il testo con la riga del passo 1:

```sh
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo 'ssh-ed25519 AAAAC3...example backuppc@backuppc' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
```

**3. Provare l'accesso da BackupPC.** BackupPC esegue `ssh` come utente `backuppc`. Questo passo registra anche la chiave host del computer. Senza, il primo backup fallisce.

```sh
runagent -m backuppc1 podman exec -ti -u backuppc backuppc-app ssh -o StrictHostKeyChecking=accept-new root@192.0.2.10 whoami
```

L'ultima riga della risposta deve essere `root`, senza richiesta di password. Prima compare `Warning: Permanently added '192.0.2.10' (ED25519) to the list of known hosts.` Con un vecchio `sshd` possono comparire anche alcune righe che iniziano con `** WARNING: connection is not using a post-quantum key exchange algorithm`. Questo rumore è normale. Il backup funziona comunque.

**4. Verificare che rsync funzioni sul computer.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app ssh root@192.0.2.10 rsync --version
```

La prima riga mostra la versione di rsync, per esempio `rsync  version 3.2.7  protocol version 31`.

**5. Aggiungere il computer.** Accedere a BackupPC come amministratore. Fare clic su **Edit Hosts**. La tabella ha le colonne `host`, `dhcp`, `user` e `moreUsers`. Fare clic su **Add** (aggiungi) e compilare:

- `host`: `linux-pc1`
- `dhcp`: lasciare senza spunta
- `user`: `alice`. Deve essere un nome di accesso esistente.
- `moreUsers`: vuoto

Fare clic su **Save** (salva). La riga `linux-pc1	0	alice` compare in `/etc/backuppc/hosts`.

**6. Impostare l'indirizzo e il trasferimento.** Scegliere `linux-pc1` in **Select a host...** (selezionare un host), poi fare clic su **Edit Config** (modifica configurazione). La pagina ha quattro schede: **Backup Settings** (configurazione backup), **Email**, **Schedule** (pianificazione) e **Xfer**. Ogni impostazione ha una casella **Override** (sovrascrivi). Spuntarla, altrimenti il valore non vale per questo computer. Fare clic su **Save** prima di passare a un'altra scheda.

- Scheda **Xfer**, sezione **Xfer Settings** (configurazione Xfer): spuntare **Override** per `XferMethod` e scegliere `rsync`. L'impostazione predefinita del modulo è `smb`, quindi questa modifica è necessaria. La pagina si ricarica e mostra la sezione **Rsync Settings** (configurazione Rsync).
- Scheda **Xfer**, sezione **Rsync Settings**: spuntare **Override** per `RsyncShareName`. Il valore predefinito è `/`. Sostituirlo con la cartella da salvare, per esempio `/home`. Fare clic su **Add** per altre cartelle.
- Scheda **Backup Settings**, sezione **Client Lookup**: spuntare **Override** per `ClientNameAlias`, fare clic su **Add** e digitare `192.0.2.10`.

Le impostazioni finiscono in `/etc/backuppc/pc/linux-pc1.pl` nel container (volume `conf`).

Se il nome `linux-pc1` si risolve in DNS, `ClientNameAlias` non è necessario. Impostarlo comunque: un nome che si risolve in un altro indirizzo manda il backup nel posto sbagliato.

**7. Eseguire il primo backup completo.** Selezionare `linux-pc1`, poi fare clic su **Start Full Backup** (avvia backup completo). Una pagina chiede **Are you sure?** (sicuro?). Fare di nuovo clic su **Start Full Backup**. Aprire la pagina dell'host dopo qualche minuto.

![Il riepilogo di un computer](../images/host-summary.png)

Il backup è riuscito quando la pagina dell'host dice `Last status is state "idle" (done)` e la tabella **Backup Summary** (prospetto backup) ha una riga di tipo `full` con `0` nella colonna `#Xfer errs`. Il `LOG file` (file log) del computer contiene una riga come questa:

```
full backup 0 complete, 1049 files, 2304751549 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)
```

Lo `XferLOG` (TransLOG) ha la riga `Done: 0 errors, ...` a metà e `DoneGen: 0 errors, ...` verso la fine.

**Errori comuni.**

- `host not found`: il nome non si risolve dal container. Impostare `ClientNameAlias` sull'indirizzo IP, oppure correggere il DNS del nodo.
- `no ping response`: BackupPC esegue un ping al computer prima di iniziare. Per impostazione predefinita il ping funziona dal container. Consentire ICMP sul computer, oppure impostare `PingCmd` a `/bin/true` per quel computer.
- `Permission denied (publickey)`: la chiave non è in `/root/.ssh/authorized_keys`, oppure `sshd` rifiuta root. Controllare i permessi dei file del passo 2 e `PermitRootLogin`.
- `Host key verification failed`: il passo 3 non è stato eseguito, oppure la chiave host del computer è cambiata. Rimuovere la vecchia riga da `/home/backuppc/.ssh/known_hosts` ed eseguire di nuovo il passo 3.
- `rsync: command not found`: installare `rsync` sul computer.
- Il backup fallisce o non salva nulla per una condivisione: una cartella di `RsyncShareName` non esiste sul computer, o è scritta male. Controllare ogni voce sul computer, poi leggere lo `XferLOG` del backup fallito per trovare l'errore di rsync. Il messaggio di BackupPC per questo caso non è stato registrato.
- Timeout o `No route to host`: un firewall blocca la porta 22 tra il nodo e il computer.

macOS funziona allo stesso modo, con rsync su SSH. Attivare **Remote Login** (accesso remoto) nelle impostazioni di sistema. BackupPC accede come `root`, e macOS rifiuta per impostazione predefinita l'accesso SSH di root, quindi root deve accettare la chiave di BackupPC per SSH, come nella procedura per Linux. Questa procedura non è stata eseguita su un Mac.

## Aggiungere un computer Windows (SMB)

BackupPC legge i file tramite la condivisione file di Windows, con `smbclient`. Non c'è alcun software da installare sul computer. I passi sono stati eseguiti su Windows 11 con BackupPC 4.4.0.

Negli esempi il computer è `win-pc1`, con indirizzo `192.0.2.20`, e il suo proprietario è `alice`.

**1. Preparare Windows.** Creare un account per BackupPC, una cartella e una condivisione. Eseguire questi comandi in una PowerShell aperta come amministratore:

```powershell
New-LocalUser -Name backuppc -Password (ConvertTo-SecureString '<password>' -AsPlainText -Force) -PasswordNeverExpires -AccountNeverExpires
New-Item -ItemType Directory C:\Users\Public\Documents\demo
New-SmbShare -Name demo -Path C:\Users\Public\Documents\demo -ReadAccess backuppc
icacls C:\Users\Public\Documents\demo /grant "backuppc:(OI)(CI)R"
```

L'ultima riga è necessaria. Il diritto sulla condivisione non basta: senza il diritto sulla cartella stessa, il backup si ferma con `NT_STATUS_ACCESS_DENIED`. Basta un normale account locale, non serve che sia amministratore.

Il nodo deve raggiungere la porta 445 del computer. In un profilo di rete di Windows 11 di tipo Public, la regola **File and Printer Sharing (restrictive) (SMB-In)** è attiva e risponde a un nodo nella stessa subnet. Un nodo in un'altra subnet richiede una regola propria.

**2. Provare la condivisione da BackupPC.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app smbclient -L //192.0.2.20 -U backuppc
```

Inserire la password quando richiesta. L'elenco delle condivisioni deve mostrare `demo`:

```
	Sharename       Type      Comment
	---------       ----      -------
	ADMIN$          Disk      Remote Admin
	C$              Disk      Default share
	demo            Disk
	IPC$            IPC       Remote IPC
SMB1 disabled -- no workgroup available
```

L'ultima riga è normale.

**3. Aggiungere il computer.** In BackupPC, **Edit Hosts**, **Add**: `host` `win-pc1`, `user` `alice`. **Save**.

**4. Impostare il trasferimento.** Scegliere `win-pc1` in **Select a host...**, poi **Edit Config**. Spuntare **Override** per ogni impostazione e fare clic su **Save** prima di cambiare scheda.

- Scheda **Xfer**, `XferMethod`: `smb`. È già l'impostazione predefinita del modulo.
- Scheda **Xfer**, `SmbShareName`: sostituire il valore predefinito `C$` con `demo`.
- Scheda **Xfer**, `SmbShareUserName`: `backuppc`
- Scheda **Xfer**, `SmbSharePasswd`: la password di quell'account
- Scheda **Backup Settings**, `ClientNameAlias`: `192.0.2.20`

**5. Eseguire il primo backup completo.** **Start Full Backup**, poi confermare. Controllare la pagina dell'host come per Linux. Il `LOG file` mostra `full backup 0 complete, 3 files, ... 0 xferErrs (0 bad files, 0 bad shares, 0 other)`.

Un primo tentativo fallito lascia un backup di tipo `partial`. È normale. Il tentativo successivo lo riutilizza.

**Errori comuni.** BackupPC li mostra nel `LOG file` e nello `XferLOG`, e lo stato dell'host diventa `idle (backup failed)`.

- `host not found`: usare `ClientNameAlias`. Un nome può anche risolversi in un indirizzo sbagliato tramite il dominio di ricerca del nodo.
- `Got fatal error during xfer (session setup failed: NT_STATUS_LOGON_FAILURE)`: il nome utente o la password sono errati.
- `Got fatal error during xfer (tree connect failed: NT_STATUS_BAD_NETWORK_NAME)`: il nome della condivisione è errato. Elencare le condivisioni con il passo 2.
- `Got fatal error during xfer (NT_STATUS_ACCESS_DENIED listing \*)`: l'account non ha il diritto di lettura sulla cartella. Eseguire la riga `icacls` del passo 1.
- `Got fatal error during xfer (No files dumped for share demo)`: il nodo non raggiunge la porta 445, un firewall la blocca. Il passo 2 mostra la causa reale: `Connection to 192.0.2.20 failed (Error NT_STATUS_IO_TIMEOUT)`.

## Aggiungere un computer Windows (rsyncd)

Un demone rsync viene eseguito sul computer. Richiede un software su Windows, ma nessun account Windows al momento del backup. I passi sono stati eseguiti su Windows 11 con BackupPC 4.4.0 e cygwin-rsyncd 3.2.3.1.

Negli esempi il computer è `win-pc2`, con indirizzo `192.0.2.20`. Il nodo ha l'indirizzo `192.0.2.10`. Il proprietario è `alice`.

**1. Installare il demone.** Usare l'installer del progetto BackupPC, [cygwin-rsyncd](https://github.com/backuppc/cygwin-rsyncd), release 3.2.3.1. Il file è `cygwin-rsyncd-3.2.3.1_installer.exe`. Non è firmato digitalmente, quindi Windows SmartScreen avvisa se lo si avvia con un doppio clic. Per installarlo senza finestra, in una PowerShell aperta come amministratore:

```powershell
Start-Process -FilePath .\cygwin-rsyncd-3.2.3.1_installer.exe -ArgumentList '/S' -Wait
Get-Service RsyncServer
```

L'installer mette i file in `C:\rsyncd` e avvia il servizio `RsyncServer`, impostato per l'avvio automatico. Non crea alcuna regola firewall.

**2. Configurare il demone.** Il file `C:\rsyncd\rsyncd.conf` dell'installer ha un modulo `[cDrive]` con `auth users = UUU` e `hosts allow = 192.1.1.100, 192.1.1.101`. Sostituire il modulo con uno proprio, per esempio:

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

`hosts allow` deve contenere l'indirizzo del nodo. Altrimenti il backup fallisce con `@ERROR: access denied`. `read only = true` è sufficiente per i backup. Usare `false` se si vogliono ripristinare file su questo computer.

Aggiungere l'utente a `C:\rsyncd\rsyncd.secrets`, come riga `backup:<password>`. Il file dell'installer contiene solo commenti. Poi riavviare il servizio:

```powershell
Restart-Service RsyncServer
```

**3. Aprire la porta 873.** Il passo del firewall è necessario. Senza, il backup resta bloccato e non dà alcun errore.

```powershell
New-NetFirewallRule -DisplayName 'rsyncd BackupPC' -Direction Inbound -Protocol TCP -LocalPort 873 -RemoteAddress 192.0.2.10 -Action Allow
```

**4. Aggiungere il computer.** In BackupPC, **Edit Hosts**, **Add**: `host` `win-pc2`, `user` `alice`. **Save**.

**5. Impostare il trasferimento.** Scegliere `win-pc2`, **Edit Config**. Spuntare **Override** per ogni impostazione e fare clic su **Save** prima di cambiare scheda.

- Scheda **Xfer**, `XferMethod`: `rsyncd`. La pagina si ricarica e mostra la sezione **Rsyncd Settings** (configurazione Rsyncd).
- Scheda **Xfer**, `RsyncShareName`: sostituire il valore predefinito `/` con `docs`.
- Scheda **Xfer**, `RsyncdUserName`: `backup`
- Scheda **Xfer**, `RsyncdPasswd`: la password del file secrets
- Scheda **Backup Settings**, `ClientNameAlias`: `192.0.2.20`. Impostarlo prima del primo backup, altrimenti BackupPC prova prima il nome `win-pc2`.

`RsyncdClientPort` resta `873`.

**6. Eseguire il primo backup completo.** **Start Full Backup**, poi confermare. Il `LOG file` mostra `full backup 0 complete, 3 files, 59 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)`. In `C:\rsyncd\rsyncd.log` compare `rsync allowed access on module docs from ... (192.0.2.10)`.

**Errori comuni.** Il testo dopo `@ERROR` è nello `XferLOG`. Leggerlo con `BackupPC_zcat`, come utente `backuppc`.

- `host not found`: usare `ClientNameAlias`.
- `@ERROR: access denied to docs from ... (192.0.2.10)`, poi `rsync error: error starting client-server protocol (code 5)` e `Got fatal error during xfer (No files dumped for share docs)`: `hosts allow` in `rsyncd.conf` non contiene l'indirizzo del nodo.
- `@ERROR: auth failed on module docs`: l'utente o la password non corrispondono al file secrets.
- `@ERROR: Unknown module 'docz'`: `RsyncShareName` non corrisponde al nome del modulo in `rsyncd.conf`.
- Nessun errore e l'host resta in `backup in progress`: un firewall blocca la porta 873. rsync attende fino a 20 ore. Controllare dal nodo con `nc -zv 192.0.2.20 873`, poi fermare il backup con **Stop/Dequeue Backup** (arresta/disaccoda backup).

## Risoluzione dei problemi

Controllare i servizi:

```sh
runagent -m backuppc1 systemctl --user status backuppc.service backuppc-app.service
```

Leggere i log, come root sul nodo. Apache e BackupPC scrivono nel journal del modulo:

```sh
journalctl -t backuppc1 -n 100
```

Aprire una shell nel container, oppure una shell come utente del modulo:

```sh
runagent -m backuppc1 podman exec -ti backuppc-app sh
runagent -m backuppc1
```

Problemi comuni:

- **La pagina risponde 401 o ripete la richiesta di accesso.** In modalità LDAP, controllare che il dominio utenti sia raggiungibile e che l'utente sia una voce di classe `person`. In modalità basic, salvare di nuovo le Impostazioni.
- **Un utente accede ma non vede alcun computer.** Il nome di accesso deve corrispondere a `user` o `moreUsers` del computer. Controllare l'elenco degli host.
- **Un utente dovrebbe essere amministratore ma non lo è.** Controllare `admin_group`, poi eseguire `backuppc-admins.service` a mano e cercare nel journal `Group ... not found`.
- **Nessuna email.** Configurare lo smarthost del cluster, poi eseguire la prova della posta descritta sopra.
- **Il primo avvio richiede un po' di tempo.** Il container crea una chiave RSA da 4096 bit e sistema i proprietari dei volumi. Il modulo lo attende fino a 120 secondi.
- **Il salvataggio delle Impostazioni fallisce con `domain_already_used_in_traefik`.** Un'altra rotta usa il nome. Scegliere un altro `host`.
