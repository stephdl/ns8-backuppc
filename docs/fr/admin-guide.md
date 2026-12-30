# Guide de l'administrateur

[English](../admin-guide.md) · **Français** · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Ce guide s'adresse à l'administrateur NS8 qui exploite le module et y ajoute des ordinateurs. Pour l'usage quotidien de l'interface web, voir le [guide de l'utilisateur](user-guide.md). Pour le fonctionnement interne, voir l'[architecture](architecture.md).

## Installation

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

La commande renvoie le nom de l'instance :

```json
{"module_id": "backuppc1", "image_name": "backuppc", "image_url": "ghcr.io/stephdl/backuppc:latest"}
```

Ce guide utilise `backuppc1`. Le module a besoin de Traefik sur le nœud. Il demande le droit de créer une route Traefik, et de lire les domaines utilisateur.

## Paramètres

Ouvrez le module dans l'interface NS8, puis **Paramètres**. Les mêmes champs existent dans l'action `configure-module`.

![La page Paramètres](../images/settings.png)

| Libellé de la page Paramètres | Champ de l'API | Signification |
|---|---|---|
| Nom d'hôte BackupPC (FQDN) | `host` | Nom complet de l'interface web, par exemple `backuppc.example.org`. Il doit contenir un point. L'action échoue avec `domain_already_used_in_traefik` quand une autre route l'utilise. |
| Request a Let's Encrypt certificate (demander un certificat Let's Encrypt) | `lets_encrypt` | `true` demande un certificat Let's Encrypt. Il faut un nom public qui pointe vers le nœud. |
| Sauvegarder le pool BackupPC | `backup_pool` | `true` ajoute le volume `data` à la sauvegarde du cluster. Désactivé par défaut. Voir [Sauvegarde du cluster](#sauvegarde-du-cluster). Une clé absente conserve la valeur enregistrée. |
| Choisir un domaine utilisateur ou l'authentification de base | `ldap_domain` | `basic` pour un seul utilisateur local, ou le nom d'un domaine utilisateur pour la connexion LDAP. |
| Nom d'utilisateur | `auth_user` | L'utilisateur de l'authentification de base. Utilisé seulement avec `basic`. |
| Mot de passe | `auth_pass` | Le mot de passe de cet utilisateur. Utilisé seulement avec `basic`. En mode basic, une valeur vide conserve le mot de passe enregistré. |
| Groupe des administrateurs | `admin_group` | Un groupe du domaine utilisateur. Ses membres sont administrateurs de BackupPC. LDAP uniquement. |
| absent de la page | `admin_email` | L'adresse qui reçoit les alertes de BackupPC. |
| absent de la page | `http2https` | Ignoré. Conservé pour les anciens appelants de l'API. HTTP est toujours redirigé vers HTTPS. |

Quelques points :

- `host`, `lets_encrypt`, `ldap_domain`, `auth_pass` et `auth_user` sont exigés par l'API. En mode LDAP, envoyez des chaînes vides pour `auth_user` et `auth_pass`. En mode basic, `auth_user` doit avoir une valeur. `auth_pass` doit aussi avoir une valeur, sauf si un mot de passe est déjà enregistré : un `auth_pass` vide le conserve.
- Sur une nouvelle installation, un `admin_group` absent devient `domain admins`. Sur une instance existante, une clé absente conserve la valeur enregistrée. Une chaîne vide désigne les anciens administrateurs, voir [Administrateurs](#administrateurs).
- `admin_email` n'est pas dans la page Paramètres. Définissez-le avec l'API. Une valeur vide laisse `$Conf{EMailAdminUserName}` en l'état, elle n'annule donc pas une adresse définie auparavant. Pour revenir à la valeur par défaut, remettez `$Conf{EMailAdminUserName}` à `backuppc` à la main, avec `runagent -m backuppc1 podman exec backuppc-app backuppc-set-conf EMailAdminUserName backuppc`. Une clé absente conserve la valeur enregistrée.
- La page Paramètres n'envoie que `host`, `lets_encrypt`, `ldap_domain`, `auth_user`, `auth_pass`, `admin_group` et `backup_pool`. Elle n'affiche jamais le mot de passe enregistré, et un champ vide le conserve. L'enregistrement de la page ne modifie jamais `admin_email`.

Exemple avec un domaine utilisateur LDAP :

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

Relisez les paramètres avec :

```sh
api-cli run get-configuration --agent module/backuppc1
```

La réponse liste aussi les domaines utilisateur que vous pouvez choisir, dans `user_domains_list`. Elle ne renvoie jamais `auth_pass`.

Le module conserve `auth_pass` dans `state/secrets/auth.env`, mode 0600, et non dans l'environnement du module ou dans Redis. La sauvegarde du cluster du module contient ce fichier, une restauration conserve donc le mot de passe de base.

## Connexion : LDAP ou basic

Apache demande une authentification avant que BackupPC n'affiche quoi que ce soit. Il n'y a pas de page anonyme.

**LDAP.** Choisissez un domaine utilisateur dans `ldap_domain`. Les utilisateurs se connectent avec leur nom d'utilisateur et leur mot de passe du domaine. Le nom d'utilisateur est l'`uid` sur un domaine OpenLDAP et le `sAMAccountName` sur Active Directory. Seules les entrées de classe `person` peuvent se connecter. La casse de l'identifiant n'a pas d'importance, BackupPC voit le nom tel qu'il est enregistré dans LDAP. Le module trouve le serveur LDAP tout seul, voir la [découverte](architecture.md#découverte-ldap). Chaque modification du domaine utilisateur est suivie d'un redémarrage des services du module.

**Basic.** Choisissez `basic`. Un seul utilisateur, défini par `auth_user` et `auth_pass`, se connecte. Le mot de passe est stocké sous forme de hachage bcrypt dans le conteneur. Utilisez le mode basic pour un petit site, ou pour un premier essai. Il n'a qu'un compte, tous les ordinateurs sont donc vus par un administrateur.

## Administrateurs

Un administrateur voit tous les ordinateurs et toute la configuration. Le module écrit `$Conf{CgiAdminUsers}` à chaque démarrage du conteneur. La liste dépend du mode de connexion :

- LDAP avec `admin_group` défini : les membres de ce groupe, et personne d'autre. Si le groupe n'existe pas ou est vide, seul `backuppc` reste.
- LDAP sans `admin_group` (vide) : la valeur `backuppc administrator`, comme dans les anciennes versions. BackupPC la lit comme deux noms, les utilisateurs `backuppc` et `administrator` sont donc administrateurs. Les noms sont comparés sans tenir compte de la casse, le compte Active Directory `Administrator` est donc lui aussi administrateur. Définissez `admin_group` pour éviter cela.
- Basic : `backuppc` et `auth_user`.

Les membres du groupe sont lus au démarrage du service, puis toutes les heures par l'unité `backuppc-admins.timer`. Aucun redémarrage n'est nécessaire, les sauvegardes en cours continuent. Pour appliquer un changement immédiatement :

```sh
runagent -m backuppc1 systemctl --user start backuppc-admins.service
```

Le groupe est lu selon ces règles :

- Sur OpenLDAP, le groupe est un `posixGroup` trouvé par son `cn`. Sur Active Directory, c'est un `group` trouvé par son `sAMAccountName`.
- Sur Active Directory, les groupes imbriqués et les ordinateurs sont ignorés.
- Un membre dont le nom contient un espace est ignoré, avec un avertissement dans le journal. La liste est découpée sur les espaces, « John Smith » ferait donc de « John » un administrateur.
- Si le serveur LDAP est injoignable, la dernière liste connue reste en place.

Les noms sont comparés sans tenir compte de la casse, et seuls les noms entiers correspondent. En mode LDAP avec un groupe, les modifications manuelles de `$Conf{CgiAdminUsers}` sont remplacées à la prochaine actualisation. Dans les autres modes, les noms que vous ajoutez à la main restent. Une valeur `*` définie à la main, qui signifie tout le monde, reste aussi, sauf quand un groupe est utilisé.

## Droits par ordinateur

Un utilisateur qui n'est pas administrateur ne voit que les ordinateurs qu'il possède. Un ordinateur a deux champs de propriété dans la liste des machines de BackupPC (**Edit Hosts** (Modifier les machines), réservé aux administrateurs) :

- `user` : le propriétaire. Un seul nom.
- `moreUsers` : d'autres utilisateurs, séparés par des virgules. Ils ont les mêmes droits que le propriétaire.

Les noms doivent correspondre à l'identifiant de connexion. La casse n'a pas d'importance. Le module applique un correctif pour cela, `doe` n'est donc jamais confondu avec `john.doe`.

![La liste des machines](../images/host-list.png)

## Alertes et email

BackupPC envoie les alertes à `$Conf{EMailAdminUserName}`, défini par `admin_email`. Il envoie les messages sur les sauvegardes manquantes au propriétaire de l'ordinateur. Avec une connexion LDAP, `$Conf{EMailUserDestDomain}` devient `@` suivi du domaine utilisateur, mais seulement s'il était vide. La propriétaire `alice` reçoit donc ses messages à l'adresse `alice@example.org`.

Le conteneur envoie les emails avec `msmtp`, par le smarthost du cluster. Le module lit le smarthost à chaque démarrage du conteneur. Quand le smarthost change, les services redémarrent en quelques secondes, et le conteneur génère un nouveau `/etc/msmtprc`. L'expéditeur est le nom d'utilisateur du smarthost quand il ressemble à une adresse. Sinon, c'est `backuppc@` suivi du nom du nœud. L'expéditeur défini dans BackupPC (`EMailFromUserName`) n'y change rien.

Testez l'email depuis le nœud. Remplacez l'adresse par une boîte aux lettres que vous pouvez lire :

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app /usr/local/BackupPC/bin/BackupPC_sendEmail -u admin@example.org
```

La commande affiche une ligne et se termine avec le code 0 :

```
Sending test email using /usr/sbin/sendmail -t -f backuppc
```

Elle ne vous dit pas que le message est parti. Regardez dans la boîte aux lettres, ou dans le journal du serveur de messagerie. Le message a pour objet `BackupPC test email`. L'expéditeur est `backuppc@node1.example.org`, le nom du nœud, puisque le smarthost n'a pas d'utilisateur. Le `-f backuppc` de la ligne ci-dessus est remplacé par `msmtp`. Un nœud du cluster peut envoyer par le module de messagerie NS8 sans authentification.

## Sauvegarde du cluster

Le module fait partie de la sauvegarde du cluster NS8. Elle enregistre l'environnement du module et trois volumes : `conf`, `home` et `logs`. Elle enregistre aussi `data` quand **Sauvegarder le pool BackupPC** est activé.

- `conf` contient `config.pl`, la liste des machines et les réglages par machine.
- `home` contient les clés SSH de BackupPC. Les ordinateurs qui leur font confiance continuent de fonctionner après une restauration.
- `logs` contient les journaux de BackupPC.
- `data` contient les sauvegardes elles-mêmes, le pool. Il n'est pas enregistré par défaut, car il peut rendre la sauvegarde du cluster beaucoup trop volumineuse.

Pour enregistrer le pool, activez **Sauvegarder le pool BackupPC** dans les Paramètres, ou envoyez `backup_pool: true` à `configure-module`. L'option est désactivée sur une nouvelle installation et après une mise à jour. Quand elle est activée, le module arrête BackupPC au début de chaque sauvegarde du cluster, et le redémarre à la fin. BackupPC redémarre même quand la sauvegarde du cluster échoue. Une sauvegarde BackupPC en cours à ce moment-là est interrompue. BackupPC la marque comme partielle et la relance plus tard. Avec un gros pool, BackupPC reste arrêté pendant toute la sauvegarde du cluster. Si vous aviez arrêté BackupPC vous-même, la sauvegarde du cluster le laisse arrêté.

Une restauration ramène :

- les paramètres : nom d'hôte, mode de connexion, utilisateur et mot de passe de base, groupe des administrateurs et adresse d'alerte,
- la liste des machines et les réglages de chaque ordinateur,
- `config.pl`, et les clés SSH avec `known_hosts`. Un ordinateur qui faisait confiance aux anciennes clés accepte le module restauré sans aucun changement,
- le pool et l'historique des sauvegardes, seulement si l'option du pool était activée au moment de la sauvegarde. L'option est de nouveau activée après la restauration.

Sans le pool, une restauration ne ramène pas l'historique des sauvegardes. Le pool démarre vide, les pages des machines indiquent `This PC has never been backed up!!`, et le résumé liste les ordinateurs parmi les machines sans sauvegarde. La page d'un ordinateur peut encore afficher son ancienne ligne d'état, par exemple `idle (restore done)` avec une date ancienne. Cela vient du fichier d'état du volume `logs`.

Quand vous restaurez sur un nœud où l'instance d'origine tourne encore, la nouvelle instance a le même nom d'hôte. Les deux répondent alors pour ce nom dans Traefik. Changez d'abord le nom d'hôte de l'une d'elles dans les Paramètres, ou supprimez l'instance d'origine.

Activez l'option du pool, ou sauvegardez le volume `data` avec un autre outil, si vous avez besoin de l'historique après la perte du disque.

Une restauration, un clonage et un déplacement désactivent Let's Encrypt, parce que le DNS peut encore pointer vers l'ancien nœud. Réactivez-le dans les Paramètres quand le nom d'hôte pointe vers le nouveau.

## Mise à jour

Mettez à jour depuis le Software center (centre des logiciels), ou avec `update-module`. La mise à jour :

- supprime l'ancienne clé `DOCKER_BACKUPPC_IMAGE` de l'ancienne image,
- active la redirection HTTPS quand une ancienne installation l'avait désactivée,
- redémarre les services,
- active l'actualisation horaire des administrateurs sur les installations qui ne l'avaient pas.

Le premier démarrage d'une nouvelle version de BackupPC exécute `configure.pl`, qui réécrit `config.pl` dans le volume `conf`. Il n'y a pas de retour possible. Sauvegardez le module avant de le mettre à jour.

## Désinstallation

```sh
remove-module --no-preserve backuppc1
```

`--no-preserve` supprime aussi les volumes, les sauvegardes sont donc perdues. La commande supprime également la route Traefik.

## Ajouter un ordinateur Linux (rsync via SSH)

BackupPC se connecte en `root` sur l'ordinateur avec une clé SSH, puis exécute `rsync`. Les droits root sont nécessaires pour lire tous les fichiers, et pour les restaurer avec leurs propriétaires.

Dans les exemples :

- l'instance BackupPC est `backuppc1`,
- l'ordinateur est `linux-pc1`, avec l'adresse `192.0.2.10`,
- son propriétaire est `alice`.

**Avant de commencer.** L'ordinateur a besoin de `sshd` et de `rsync`, et le nœud doit atteindre le port 22 de l'ordinateur. La connexion root doit accepter une clé. Sur la plupart des distributions, c'est le réglage par défaut (`PermitRootLogin prohibit-password`).

**1. Lisez la clé publique de BackupPC.** Le module crée une clé ed25519 et une clé RSA à son premier démarrage.

```sh
runagent -m backuppc1 podman exec backuppc-app cat /home/backuppc/.ssh/id_ed25519.pub
```

La réponse tient sur une ligne, du type `ssh-ed25519 AAAAC3...example backuppc@backuppc`.

**2. Autorisez la clé sur l'ordinateur.** Sur `linux-pc1`, en root, remplacez le texte par la ligne de l'étape 1 :

```sh
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo 'ssh-ed25519 AAAAC3...example backuppc@backuppc' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
```

**3. Testez la connexion depuis BackupPC.** BackupPC exécute `ssh` avec l'utilisateur `backuppc`. Cette étape enregistre aussi la clé d'hôte de l'ordinateur. Sans elle, la première sauvegarde échoue.

```sh
runagent -m backuppc1 podman exec -ti -u backuppc backuppc-app ssh -o StrictHostKeyChecking=accept-new root@192.0.2.10 whoami
```

La dernière ligne de la réponse doit être `root`, sans demande de mot de passe. Avant elle, vous voyez `Warning: Permanently added '192.0.2.10' (ED25519) to the list of known hosts.` Avec un ancien `sshd`, vous pouvez aussi voir quelques lignes qui commencent par `** WARNING: connection is not using a post-quantum key exchange algorithm`. Ces messages sont normaux. Ils n'empêchent pas la sauvegarde.

**4. Vérifiez que rsync s'exécute sur l'ordinateur.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app ssh root@192.0.2.10 rsync --version
```

La première ligne indique la version de rsync, par exemple `rsync  version 3.2.7  protocol version 31`.

**5. Ajoutez l'ordinateur.** Connectez-vous à BackupPC en tant qu'administrateur. Cliquez sur **Edit Hosts**. Le tableau a les colonnes `host`, `dhcp`, `user` et `moreUsers`. Cliquez sur **Add** (Ajouter) et remplissez :

- `host` : `linux-pc1`
- `dhcp` : laissez la case décochée
- `user` : `alice`. Ce doit être un identifiant de connexion existant.
- `moreUsers` : vide

Cliquez sur **Save** (Sauvegarder). La ligne `linux-pc1	0	alice` apparaît dans `/etc/backuppc/hosts`.

**6. Définissez l'adresse et le transfert.** Choisissez `linux-pc1` dans **Select a host...** (Choisissez un hôte...), puis cliquez sur **Edit Config** (Modifier la configuration). La page a quatre onglets : **Backup Settings** (Paramètres de sauvegarde), **Email** (Courriel), **Schedule** (Horaire) et **Xfer**. Chaque réglage a une case **Override** (Écraser). Cochez-la, sinon la valeur ne compte pas pour cet ordinateur. Cliquez sur **Save** avant de passer à un autre onglet.

- Onglet **Xfer**, section **Xfer Settings** (Paramètres des transferts) : cochez **Override** pour `XferMethod` et choisissez `rsync`. La valeur par défaut du module est `smb`, ce changement est donc nécessaire. La page se recharge et affiche la section **Rsync Settings** (Paramètres de Rsync).
- Onglet **Xfer**, section **Rsync Settings** : cochez **Override** pour `RsyncShareName`. La valeur par défaut est `/`. Remplacez-la par le dossier à sauvegarder, par exemple `/home`. Cliquez sur **Add** pour ajouter d'autres dossiers.
- Onglet **Backup Settings**, section **Client Lookup** (Consultation des clients) : cochez **Override** pour `ClientNameAlias`, cliquez sur **Add**, et saisissez `192.0.2.10`.

Les réglages sont écrits dans `/etc/backuppc/pc/linux-pc1.pl` dans le conteneur (volume `conf`).

Si le nom `linux-pc1` se résout dans le DNS, `ClientNameAlias` n'est pas nécessaire. Définissez-le quand même : un nom qui se résout vers une autre adresse envoie la sauvegarde au mauvais endroit.

**7. Lancez la première sauvegarde complète.** Sélectionnez `linux-pc1`, puis cliquez sur **Start Full Backup** (Démarrer la sauvegarde complète). Une page demande **Are you sure?** (Êtes-vous certain ?). Cliquez à nouveau sur **Start Full Backup**. Ouvrez la page de la machine après quelques minutes.

![Le résumé d'un ordinateur](../images/host-summary.png)

La sauvegarde a réussi quand la page de la machine indique `Last status is state "idle" (done)`, et que le tableau **Backup Summary** (Résumé de la sauvegarde) a une ligne de type `full` avec `0` dans la colonne `#Xfer errs`. Le journal `LOG file` de l'ordinateur contient une ligne comme celle-ci :

```
full backup 0 complete, 1049 files, 2304751549 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)
```

Le `XferLOG` contient la ligne `Done: 0 errors, ...` au milieu, et `DoneGen: 0 errors, ...` vers la fin.

**Erreurs courantes.**

- `host not found` : le nom ne se résout pas depuis le conteneur. Mettez l'adresse IP dans `ClientNameAlias`, ou corrigez le DNS du nœud.
- `no ping response` : BackupPC envoie un ping à l'ordinateur avant de démarrer. Le ping fonctionne depuis le conteneur par défaut. Autorisez ICMP sur l'ordinateur, ou mettez `PingCmd` à `/bin/true` pour lui.
- `Permission denied (publickey)` : la clé n'est pas dans `/root/.ssh/authorized_keys`, ou `sshd` refuse root. Vérifiez les droits des fichiers de l'étape 2 et `PermitRootLogin`.
- `Host key verification failed` : l'étape 3 n'a pas été faite, ou la clé d'hôte de l'ordinateur a changé. Retirez l'ancienne ligne de `/home/backuppc/.ssh/known_hosts` et refaites l'étape 3.
- `rsync: command not found` : installez `rsync` sur l'ordinateur.
- La sauvegarde échoue ou n'enregistre rien pour un partage : un dossier de `RsyncShareName` n'existe pas sur l'ordinateur, ou est mal orthographié. Vérifiez chaque entrée sur l'ordinateur, puis lisez le `XferLOG` de la sauvegarde en échec pour y trouver l'erreur rsync. Le message de BackupPC pour ce cas n'a pas été relevé.
- Délai dépassé ou `No route to host` : un pare-feu bloque le port 22 entre le nœud et l'ordinateur.

macOS fonctionne de la même façon, avec rsync via SSH. Activez **Remote Login** (connexion à distance) dans les réglages système. BackupPC se connecte en `root`, et macOS refuse root en SSH par défaut, root doit donc accepter la clé de BackupPC pour SSH, comme dans la procédure Linux. Cela n'a pas été exécuté sur un Mac.

## Ajouter un ordinateur Windows (SMB)

BackupPC lit les fichiers par le partage de fichiers Windows, avec `smbclient`. Aucun logiciel à installer sur l'ordinateur. Les étapes ont été exécutées sur Windows 11 avec BackupPC 4.4.0.

Dans les exemples, l'ordinateur est `win-pc1`, avec l'adresse `192.0.2.20`, et son propriétaire est `alice`.

**1. Préparez Windows.** Créez un compte pour BackupPC, un dossier et un partage. Exécutez ceci dans un PowerShell ouvert en tant qu'administrateur :

```powershell
New-LocalUser -Name backuppc -Password (ConvertTo-SecureString '<password>' -AsPlainText -Force) -PasswordNeverExpires -AccountNeverExpires
New-Item -ItemType Directory C:\Users\Public\Documents\demo
New-SmbShare -Name demo -Path C:\Users\Public\Documents\demo -ReadAccess backuppc
icacls C:\Users\Public\Documents\demo /grant "backuppc:(OI)(CI)R"
```

La dernière ligne est nécessaire. Le droit sur le partage ne suffit pas : sans le droit sur le dossier lui-même, la sauvegarde s'arrête avec `NT_STATUS_ACCESS_DENIED`. Un compte local normal fonctionne, il n'a pas besoin d'être administrateur.

Le nœud doit atteindre le port 445 de l'ordinateur. Sur un profil réseau Windows 11 de type Public, la règle **File and Printer Sharing (restrictive) (SMB-In)** (Partage de fichiers et d'imprimantes) est active et répond à un nœud du même sous-réseau. Un nœud d'un autre sous-réseau a besoin de sa propre règle.

**2. Testez le partage depuis BackupPC.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app smbclient -L //192.0.2.20 -U backuppc
```

Saisissez le mot de passe quand il est demandé. La liste des partages doit montrer `demo` :

```
	Sharename       Type      Comment
	---------       ----      -------
	ADMIN$          Disk      Remote Admin
	C$              Disk      Default share
	demo            Disk
	IPC$            IPC       Remote IPC
SMB1 disabled -- no workgroup available
```

La dernière ligne est normale.

**3. Ajoutez l'ordinateur.** Dans BackupPC, **Edit Hosts**, **Add** : `host` `win-pc1`, `user` `alice`. **Save**.

**4. Réglez le transfert.** Choisissez `win-pc1` dans **Select a host...**, puis **Edit Config**. Cochez **Override** pour chaque réglage, et cliquez sur **Save** avant de changer d'onglet.

- Onglet **Xfer**, `XferMethod` : `smb`. C'est déjà la valeur par défaut du module.
- Onglet **Xfer**, `SmbShareName` : remplacez la valeur par défaut `C$` par `demo`.
- Onglet **Xfer**, `SmbShareUserName` : `backuppc`
- Onglet **Xfer**, `SmbSharePasswd` : le mot de passe de ce compte
- Onglet **Backup Settings**, `ClientNameAlias` : `192.0.2.20`

**5. Lancez la première sauvegarde complète.** **Start Full Backup**, puis confirmez. Vérifiez la page de la machine comme pour Linux. Le `LOG file` affiche `full backup 0 complete, 3 files, ... 0 xferErrs (0 bad files, 0 bad shares, 0 other)`.

Un premier essai en échec laisse une sauvegarde de type `partial`. C'est normal. L'essai suivant la réutilise.

**Erreurs courantes.** BackupPC les affiche dans le `LOG file` et le `XferLOG`, et l'état de la machine devient `idle (backup failed)`.

- `host not found` : utilisez `ClientNameAlias`. Un nom peut aussi se résoudre vers une mauvaise adresse à cause du domaine de recherche du nœud.
- `Got fatal error during xfer (session setup failed: NT_STATUS_LOGON_FAILURE)` : le nom d'utilisateur ou le mot de passe est faux.
- `Got fatal error during xfer (tree connect failed: NT_STATUS_BAD_NETWORK_NAME)` : le nom du partage est faux. Listez les partages avec l'étape 2.
- `Got fatal error during xfer (NT_STATUS_ACCESS_DENIED listing \*)` : le compte n'a pas le droit de lecture sur le dossier. Exécutez la ligne `icacls` de l'étape 1.
- `Got fatal error during xfer (No files dumped for share demo)` : le nœud n'atteint pas le port 445, un pare-feu le bloque. L'étape 2 montre la cause réelle : `Connection to 192.0.2.20 failed (Error NT_STATUS_IO_TIMEOUT)`.

## Ajouter un ordinateur Windows (rsyncd)

Un démon rsync s'exécute sur l'ordinateur. Il demande un logiciel sous Windows, mais aucun compte Windows au moment de la sauvegarde. Les étapes ont été exécutées sur Windows 11 avec BackupPC 4.4.0 et cygwin-rsyncd 3.2.3.1.

Dans les exemples, l'ordinateur est `win-pc2`, avec l'adresse `192.0.2.20`. Le nœud a l'adresse `192.0.2.10`. Le propriétaire est `alice`.

**1. Installez le démon.** Utilisez l'installateur du projet BackupPC, [cygwin-rsyncd](https://github.com/backuppc/cygwin-rsyncd), version 3.2.3.1. Le fichier est `cygwin-rsyncd-3.2.3.1_installer.exe`. Il n'est pas signé, Windows SmartScreen vous avertit donc si vous le lancez par un double-clic. Pour l'installer sans fenêtre, dans un PowerShell ouvert en tant qu'administrateur :

```powershell
Start-Process -FilePath .\cygwin-rsyncd-3.2.3.1_installer.exe -ArgumentList '/S' -Wait
Get-Service RsyncServer
```

L'installateur place les fichiers dans `C:\rsyncd` et démarre le service `RsyncServer`, réglé sur un démarrage automatique. Il ne crée pas de règle de pare-feu.

**2. Configurez le démon.** Le fichier `C:\rsyncd\rsyncd.conf` de l'installateur contient un module `[cDrive]` avec `auth users = UUU` et `hosts allow = 192.1.1.100, 192.1.1.101`. Remplacez ce module par le vôtre, par exemple :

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

`hosts allow` doit contenir l'adresse du nœud. Sinon la sauvegarde échoue avec `@ERROR: access denied`. `read only = true` suffit pour les sauvegardes. Mettez `false` si vous voulez restaurer des fichiers sur cet ordinateur.

Ajoutez l'utilisateur dans `C:\rsyncd\rsyncd.secrets`, sous la forme d'une ligne `backup:<password>`. Le fichier de l'installateur ne contient que des commentaires. Redémarrez ensuite le service :

```powershell
Restart-Service RsyncServer
```

**3. Ouvrez le port 873.** L'étape du pare-feu est nécessaire. Sans elle, la sauvegarde reste bloquée et ne donne aucune erreur.

```powershell
New-NetFirewallRule -DisplayName 'rsyncd BackupPC' -Direction Inbound -Protocol TCP -LocalPort 873 -RemoteAddress 192.0.2.10 -Action Allow
```

**4. Ajoutez l'ordinateur.** Dans BackupPC, **Edit Hosts**, **Add** : `host` `win-pc2`, `user` `alice`. **Save**.

**5. Réglez le transfert.** Choisissez `win-pc2`, **Edit Config**. Cochez **Override** pour chaque réglage, et cliquez sur **Save** avant de changer d'onglet.

- Onglet **Xfer**, `XferMethod` : `rsyncd`. La page se recharge et affiche la section **Rsyncd Settings** (Paramètres de Rsyncd).
- Onglet **Xfer**, `RsyncShareName` : remplacez la valeur par défaut `/` par `docs`.
- Onglet **Xfer**, `RsyncdUserName` : `backup`
- Onglet **Xfer**, `RsyncdPasswd` : le mot de passe du fichier des secrets
- Onglet **Backup Settings**, `ClientNameAlias` : `192.0.2.20`. Définissez-le avant la première sauvegarde, sinon BackupPC essaie d'abord le nom `win-pc2`.

`RsyncdClientPort` reste à `873`.

**6. Lancez la première sauvegarde complète.** **Start Full Backup**, puis confirmez. Le `LOG file` affiche `full backup 0 complete, 3 files, 59 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)`. Dans `C:\rsyncd\rsyncd.log`, vous voyez `rsync allowed access on module docs from ... (192.0.2.10)`.

**Erreurs courantes.** Le texte qui suit `@ERROR` est dans le `XferLOG`. Lisez-le avec `BackupPC_zcat`, avec l'utilisateur `backuppc`.

- `host not found` : utilisez `ClientNameAlias`.
- `@ERROR: access denied to docs from ... (192.0.2.10)`, puis `rsync error: error starting client-server protocol (code 5)` et `Got fatal error during xfer (No files dumped for share docs)` : `hosts allow` dans `rsyncd.conf` ne contient pas l'adresse du nœud.
- `@ERROR: auth failed on module docs` : l'utilisateur ou le mot de passe diffère du fichier des secrets.
- `@ERROR: Unknown module 'docz'` : `RsyncShareName` ne correspond pas au nom du module dans `rsyncd.conf`.
- Aucune erreur, et la machine reste en `backup in progress` : un pare-feu bloque le port 873. rsync attend jusqu'à 20 heures. Vérifiez depuis le nœud avec `nc -zv 192.0.2.20 873`, puis arrêtez la sauvegarde avec **Stop/Dequeue Backup** (Arrêter/annuler la sauvegarde).

## Dépannage

Vérifiez les services :

```sh
runagent -m backuppc1 systemctl --user status backuppc.service backuppc-app.service
```

Lisez les journaux, en root sur le nœud. Apache et BackupPC écrivent dans le journal du module :

```sh
journalctl -t backuppc1 -n 100
```

Ouvrez un shell dans le conteneur, ou un shell avec l'utilisateur du module :

```sh
runagent -m backuppc1 podman exec -ti backuppc-app sh
runagent -m backuppc1
```

Problèmes courants :

- **La page répond 401 ou redemande sans cesse l'authentification.** En mode LDAP, vérifiez que le domaine utilisateur est joignable, et que l'utilisateur est une entrée de classe `person`. En mode basic, enregistrez à nouveau les Paramètres.
- **Un utilisateur se connecte mais ne voit aucun ordinateur.** L'identifiant de connexion doit correspondre au champ `user` ou `moreUsers` de l'ordinateur. Vérifiez la liste des machines.
- **Un utilisateur devrait être administrateur mais ne l'est pas.** Vérifiez `admin_group`, puis lancez `backuppc-admins.service` à la main et cherchez `Group ... not found` dans le journal.
- **Aucun email.** Configurez le smarthost du cluster, puis lancez le test d'email ci-dessus.
- **Le premier démarrage est long.** Le conteneur crée une clé RSA de 4096 bits et corrige les propriétaires des volumes. Le module l'attend jusqu'à 120 secondes.
- **L'enregistrement des Paramètres échoue avec `domain_already_used_in_traefik`.** Une autre route utilise ce nom. Choisissez un autre `host`.
