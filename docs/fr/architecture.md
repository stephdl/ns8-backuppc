# Architecture

[English](../architecture.md) · **Français** · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Le fonctionnement interne de ns8-backuppc. Pour l'usage quotidien du module, voir le [guide de l'administrateur](admin-guide.md).

## Vue d'ensemble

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

Le module a un pod, `backuppc`, avec un conteneur, `backuppc-app`. Le pod publie le port 80 sur `127.0.0.1:TCP_PORT` uniquement. Traefik est le seul point d'entrée. `TCP_PORT` est attribué par NS8 (`org.nethserver.tcp-ports-demand=1`).

Le pod utilise `slirp4netns` avec `allow_host_loopback`. Il ajoute le nom `accountprovider` pour `10.0.2.2`, qui est le nœud vu depuis le pod.

## Images

Deux images sont produites par `build-images.sh` :

- `ghcr.io/stephdl/backuppc` : l'image du module. Elle contient `imageroot/` (actions, unités, utilitaires) et l'interface compilée.
- `ghcr.io/stephdl/backuppc-app` : le conteneur BackupPC, construit à partir de `backuppc-app/Containerfile`.

L'image du module nomme l'autre dans son label `org.nethserver.images`. NS8 la conserve sous `BACKUPPC_APP_IMAGE` dans l'environnement du module.

L'image du conteneur est construite sur Alpine 3.25. Une étape de construction compile BackupPC-XS 0.62 et rsync-bpc 3.1.3.3, et installe BackupPC 4.4.0 et `Net::FTP::AutoReconnect`. L'image finale n'a pas de compilateur. Elle ajoute Apache avec `mod_authnz_ldap`, `msmtp`, `rsync`, le client OpenSSH, `smbclient`, `par2`, `rrdtool` et `s6-overlay`.

Deux correctifs sont appliqués à BackupPC :

- `0001-data-dumper.patch` : le correctif amont pour `Data::Dumper` dans `configure.pl` et l'écriture de `config.pl`.
- `0002-cgi-permission.patch` : les administrateurs et les propriétaires de machines sont reconnus par leur nom exact, sans tenir compte de la casse. La version amont reconnaissait une sous-chaîne.

Avant de construire l'image du module, `build-images.sh` exécute un test rapide sur un conteneur neuf. Voir [Tests](../../README.fr.md#tests).

## Conteneur et services s6

Le conteneur fonctionne avec s6-overlay (`/init`). Il démarre en root, pour corriger les propriétaires des volumes et pour démarrer Apache. BackupPC et les processus d'Apache s'exécutent avec l'utilisateur `backuppc` (uid et gid 1000).

Trois services s6 :

- `init-backuppc` (oneshot) : exécute `backuppc-init`. Il prépare tout, puis écrit `/run/backuppc-init.done`.
- `backuppc` : le démon BackupPC, avec l'utilisateur `backuppc`. Il attend `init-backuppc`.
- `httpd` : Apache au premier plan. Il attend aussi `init-backuppc`.

Si `init-backuppc` échoue, le conteneur s'arrête (`S6_BEHAVIOUR_IF_STAGE2_FAILS=2`). L'attente n'a pas de limite de temps (`S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0`).

Ce que fait `backuppc-init`, dans l'ordre :

1. Crée les dossiers et corrige le propriétaire de `conf`, `logs` et `home`. Il ne parcourt pas le pool `data`.
2. Supprime un fichier `config.ple` périmé laissé par l'ancienne image.
3. Règle le fuseau horaire à partir de `TZ`.
4. Crée `id_rsa` (4096 bits) et `id_ed25519` dans `/home/backuppc/.ssh` s'ils sont absents.
5. Exécute le `configure.pl` de BackupPC. À chaque démarrage, il met à niveau `config.pl` dans le volume `conf` quand la version a changé.
6. Exécute `backuppc-set-admins`, qui écrit `$Conf{CgiAdminUsers}`.
7. Définit `$Conf{EMailAdminUserName}` à partir de `ADMIN_EMAIL`, s'il n'est pas vide. Avec LDAP, met `$Conf{EMailUserDestDomain}` à `@` suivi du domaine, seulement s'il était vide.
8. Écrit `/etc/msmtprc` à partir des variables `SMTP_*`.
9. Écrit le fichier d'authentification inclus par Apache, `/etc/apache2/backuppc-auth.conf` : LDAP (`AuthLDAPURL` construit à partir des variables `LDAP_*`) ou un fichier `htpasswd` bcrypt pour le mode basic.

Apache sert BackupPC avec `ScriptAlias /index.cgi` et `mod_cgi` en mode prefork. Ses journaux vont sur stdout et stderr, ils arrivent donc dans le journal.

Scripts utilitaires du conteneur :

- `backuppc-set-conf NAME VALUE [--if-equal CURRENT]` : définit une chaîne sur une ligne dans `config.pl`.
- `backuppc-set-admins` : calcule la liste des administrateurs. Il mémorise les noms qu'il a écrits dans `/etc/backuppc/.managed-admins`, il peut ainsi distinguer une modification manuelle de ses propres noms.

## Volumes

| Volume | Dans le conteneur | Contenu | Dans la sauvegarde du cluster |
|---|---|---|---|
| `data` | `/var/lib/backuppc` | Le pool et les sauvegardes de tous les ordinateurs | seulement avec `BACKUP_POOL` |
| `conf` | `/etc/backuppc` | `config.pl`, `hosts`, `pc/*.pl`, `.managed-admins` | oui |
| `home` | `/home/backuppc` | `.ssh` : clés et `known_hosts` de BackupPC | oui |
| `logs` | `/www/logs` | Journaux de BackupPC | oui |

La liste des volumes enregistrés est `imageroot/etc/state-include.conf`. Le fichier d'environnement du module est enregistré aussi. `data` est dans cette liste, une restauration monte donc toujours le volume du pool. `imageroot/etc/state-exclude.conf` l'exclut de la sauvegarde sauf si `BACKUP_POOL` vaut `True`. Voir [Points d'accroche de la sauvegarde du cluster](#points-daccroche-de-la-sauvegarde-du-cluster).

## Variables d'environnement

Le module conserve ses paramètres dans `state/environment`. Les clés principales :

| Clé | Définie par | Signification |
|---|---|---|
| `TRAEFIK_HOST` | configure-module | Nom d'hôte de l'interface web |
| `TRAEFIK_LETS_ENCRYPT` | configure-module | `True` ou `False` |
| `TRAEFIK_HTTP2HTTPS` | configure-module | Toujours `True` |
| `LDAP_DOMAIN` | configure-module | Le domaine utilisateur, ou `basic` |
| `AUTH_METHOD` | configure-module | `BASIC` ou `LDAP` |
| `AUTH_USER` | configure-module | L'utilisateur de l'authentification de base |
| `ADMIN_GROUP` | configure-module | Groupe des administrateurs. Lu par `discover-ldap`, non transmis au conteneur |
| `ADMIN_EMAIL` | configure-module | Adresse des alertes |
| `BACKUP_POOL` | configure-module | `True` ajoute le volume `data` à la sauvegarde du cluster. Absente signifie désactivé. Non transmise au conteneur |
| `BACKUPPC_APP_IMAGE` | NS8 | Image du conteneur |
| `TCP_PORT` | NS8 | Port local de la route Traefik |

Le mot de passe de base n'est pas dans l'environnement, que le cœur copie dans Redis. `configure-module` l'écrit dans `state/secrets/auth.env` (`AUTH_PASS=...`, mode 0600, répertoire 0700). `state-include.conf` liste `state/secrets`, la sauvegarde du cluster le contient donc. La restauration et le clonage ramènent le fichier, puis `configure-module` le lit.

Les autres fichiers de `state/`, écrits par les utilitaires : `smarthost.env`, `discovery_ldap.env` et `timezone.env`.

L'unité `backuppc-app.service` transmet ces variables au conteneur : `AUTH_METHOD`, `AUTH_USER`, `LDAP_*`, `SMTP_*`, `BPC_ADMIN_USERS`, `ADMIN_EMAIL` et `TZ`. `AUTH_PASS` vient de `--env-file=state/secrets/auth.env`. Un `ExecStartPre` crée un fichier vide quand il manque, car podman échoue sur un fichier d'environnement absent.

Les variables `LDAP_*` viennent de `discover-ldap` : `LDAP_HOST`, `LDAP_BIND_DN`, `LDAP_BIND_PW`, `LDAP_BASE_DN`, `LDAP_ATTRIBUTE` et `LDAP_SCOPE`. Les variables `SMTP_*` viennent de `discover-smarthost`.

## Unités systemd

Toutes les unités s'exécutent dans la session utilisateur du module (`systemctl --user`).

| Unité | Rôle |
|---|---|
| `backuppc.service` | Crée et démarre le pod. Déclare un `Requires` sur l'unité de l'application. |
| `backuppc-app.service` | Exécute le conteneur, avec `podman run`. Déclare un `BindsTo` sur l'unité du pod. |
| `backuppc-admins.service` | Oneshot. Exécute `discover-ldap` puis `refresh-admins`. Ne fait rien si le conteneur est absent ou si son initialisation n'est pas terminée. |
| `backuppc-admins.timer` | Démarre l'unité ci-dessus toutes les heures (`OnCalendar=hourly`, `Persistent=true`). Activée par `configure-module`. |

Avant que `backuppc-app.service` ne démarre le conteneur, elle exécute `discover-smarthost` (un échec est ignoré), `discover-ldap` et `expand-configuration`. Après le démarrage, elle exécute `wait-startup`, qui attend `/run/backuppc-init.done` jusqu'à 120 secondes. L'unité a `TimeoutStartSec=300`. Elle ajoute la capacité `NET_RAW`, pour que BackupPC puisse faire des pings.

## Actions

| Action | Ce qu'elle fait |
|---|---|
| `configure-module` | Vérifie que le nom d'hôte est libre dans Traefik. Écrit l'environnement. Lie le domaine utilisateur. Crée la route Traefik (toujours avec la redirection HTTPS). Active et redémarre `backuppc.service`, active la minuterie des administrateurs. |
| `get-configuration` | Renvoie les paramètres et la liste des domaines utilisateur. Elle ne renvoie jamais `auth_pass`. |
| `get-health` | Renvoie l'occupation du disque qui contient le volume `data`, stockage par défaut ou volume additionnel. `disk` contient `total`, `used`, `free`, `percent` et `mount`. `mount` est le point de montage du disque, du type `/mnt/data`, seulement pour un volume sur un disque additionnel. Il vaut `null` pour le stockage par défaut. Il vaut `null` quand le volume ne peut pas être lu. `stopped_by_backup` vaut `true` tant que la sauvegarde du cluster garde BackupPC arrêté. |
| `clone-module` | Exécute `configure-module` avec les paramètres de l'instance source. |
| `restore-module` | Copie les paramètres depuis l'environnement sauvegardé, puis exécute `configure-module`. |
| `destroy-module` | Supprime la route Traefik. |

L'entrée de `configure-module` est validée avec `validate-input.json`. La réponse de `get-configuration` avec `validate-output.json`.

`update-module.d/` s'exécute à chaque mise à jour :

- `05remove_old_image_env` : supprime `DOCKER_BACKUPPC_IMAGE`.
- `07move_auth_pass` : déplace `AUTH_PASS` de l'environnement vers `state/secrets/auth.env`, puis le retire de l'environnement. Il écrit d'abord le fichier, un échec ne fait donc jamais perdre le mot de passe. Une seconde exécution ne fait rien.
- `10force_https` : crée à nouveau la route Traefik, avec la redirection HTTPS.
- `20restart` : redémarre les services et active la minuterie des administrateurs sur les anciennes installations.

## Points d'accroche de la sauvegarde du cluster

Le cœur exécute `bin/module-dump-state` avant la sauvegarde du cluster, et `bin/module-cleanup-state` après une sauvegarde réussie. Le cœur détient le verrou `state/.module-backup.lock` pendant toute la sauvegarde. Il lit `state-exclude.conf` après `module-dump-state`.

`module-dump-state` réécrit `state-exclude.conf` à partir de `BACKUP_POOL`, à chaque sauvegarde. Une mise à jour ramène le fichier livré, qui exclut `data`, et la sauvegarde suivante le réécrit. Avec `BACKUP_POOL` désactivé, il n'arrête rien. Avec cette option activée et `backuppc-app.service` actif, il :

1. écrit le témoin `$XDG_RUNTIME_DIR/backuppc-stopped-by-backup`. Il n'est pas dans `state/`, qui est sauvegardé,
2. démarre une unité utilisateur transitoire avec `systemd-run --user --collect`. L'unité exécute `flock` sur le verrou de sauvegarde, puis `module-cleanup-state`. La sauvegarde est abandonnée si cette unité ne démarre pas, et rien n'est arrêté,
3. arrête `backuppc-app.service` et `backuppc.service`.

`module-cleanup-state` démarre `backuppc.service` et `backuppc-app.service` si le témoin existe, puis supprime le témoin. Le cœur ne l'exécute pas quand restic échoue. Le verrou est libéré quand la sauvegarde se termine, réussie ou non, l'unité transitoire l'exécute alors. Après une sauvegarde réussie, la seconde exécution ne trouve aucun témoin et ne fait rien. Si BackupPC était déjà arrêté, aucun témoin n'est écrit et les points d'accroche ne le démarrent pas.

## Événements

- `user-domain-changed` : si le domaine est celui du module, redémarre `backuppc.service`.
- `smarthost-changed` : redémarre les services du module, car le conteneur ne lit les `SMTP_*` qu'à son démarrage.

## Découverte LDAP

`bin/discover-ldap` interroge le fournisseur de comptes pour le domaine utilisateur `LDAP_DOMAIN`. Il écrit `discovery_ldap.env` avec le DN de liaison, le mot de passe, le DN de base et l'hôte. L'hôte est toujours `ldap://10.0.2.2:PORT`, le proxy du fournisseur de comptes du nœud. L'attribut de connexion est `uid` pour un domaine OpenLDAP et `sAMAccountName` pour Active Directory.

Si le domaine n'est pas disponible, par exemple pendant une restauration, il écrit une configuration de repli qui ne pointe nulle part. L'événement `user-domain-changed` la corrige dès que le domaine est de retour.

Il lit aussi les membres de `ADMIN_GROUP` et les enregistre dans `BPC_ADMIN_USERS`. Voir [Administrateurs](admin-guide.md#administrateurs) pour les règles. `refresh-admins` exécute ensuite `backuppc-set-admins` dans le conteneur en cours d'exécution, sans redémarrage.

## Découverte du smarthost

`bin/discover-smarthost` lit les paramètres du smarthost du cluster dans la réplique Redis locale. Il écrit `state/smarthost.env` : hôte, port, utilisateur, mot de passe, mode TLS et vérification du certificat, ainsi que le nom du nœud pour le domaine de messagerie. Le conteneur génère `/etc/msmtprc` à partir de ces valeurs. L'expéditeur est le nom d'utilisateur du smarthost quand il contient `@`, sinon `backuppc@` suivi du nom du nœud.

Voir la [documentation du smarthost](https://nethserver.github.io/ns8-core/core/smarthost/) (en anglais) de NS8.
