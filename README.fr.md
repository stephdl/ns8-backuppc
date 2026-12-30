# ns8-backuppc

[English](README.md) · **Français** · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

Un serveur [BackupPC](https://backuppc.github.io/backuppc/) pour [NethServer 8](https://github.com/NethServer/ns8-core).
BackupPC sauvegarde vos ordinateurs Linux, Windows et macOS par le réseau, avec rsync via SSH,
SMB ou rsyncd. Il ne stocke chaque fichier qu'une fois, le compresse, et propose une interface
web pour parcourir et restaurer.
Le module exécute BackupPC 4.4.0 dans un seul conteneur, derrière Traefik. Les utilisateurs se
connectent avec un domaine utilisateur LDAP, ou avec un seul utilisateur local en
authentification de base.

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

BackupPC va chercher les données. Les ordinateurs n'envoient rien : ils doivent seulement
accepter le serveur.
Chaque ordinateur a un propriétaire. Le propriétaire se connecte et ne voit que ses propres
ordinateurs.

## Documentation

- [Guide de l'administrateur](docs/fr/admin-guide.md) : installation, paramètres, modes de connexion et administrateurs, alertes, sauvegarde du cluster, mise à jour, dépannage, et comment ajouter des ordinateurs Linux et Windows.
- [Guide de l'utilisateur](docs/fr/user-guide.md) : pour le propriétaire d'un ordinateur. Se connecter, lancer une sauvegarde, parcourir, restaurer.
- [Architecture](docs/fr/architecture.md) : conteneur, volumes, variables, unités systemd, actions et découverte.

## Démarrage rapide

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

La commande renvoie le nom de l'instance, par exemple `backuppc1`. Remplissez ensuite la page
Paramètres, ou exécutez :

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

Let's Encrypt exige pour `host` un nom de domaine public, qui pointe vers le nœud. Ne mettez
`lets_encrypt` à `true` que dans ce cas.
HTTP est toujours redirigé vers HTTPS.

Ouvrez `https://backuppc.example.org` et connectez-vous. Ajoutez ensuite votre premier
ordinateur. Voir [Ajouter un ordinateur Linux](docs/fr/admin-guide.md#ajouter-un-ordinateur-linux-rsync-via-ssh).

![La page Paramètres du module](docs/images/settings.png)

## Limites connues

- Le volume `data`, qui contient les sauvegardes elles-mêmes, ne fait pas partie de la sauvegarde du cluster. Une restauration ramène les paramètres et la liste des machines, pas l'historique des sauvegardes.
- Le premier démarrage d'une nouvelle version de BackupPC réécrit `config.pl`, et il n'y a pas de retour possible. Sauvegardez le module avant une mise à jour.
- Le module écrit la liste des administrateurs à chaque démarrage. Ne modifiez pas `$Conf{CgiAdminUsers}` dans l'interface de BackupPC.
- Les pages de l'interface web de BackupPC viennent de BackupPC. Le module ne les traduit pas.
- Les procédures Windows du guide de l'administrateur ont été exécutées sur Windows 11 avec BackupPC 4.4.0 et cygwin-rsyncd 3.2.3.1. D'autres versions de Windows peuvent se comporter autrement.

## Tests

Les tests Robot Framework de [tests/](tests/) s'exécutent sur un nœud NS8 neuf. Le lanceur se
trouve dans `ns8-github-actions`, partagé par tous les modules. Installez-le une fois :

    curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
    install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin

Puis, depuis ce répertoire :

    run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/backuppc:latest

Ajoutez `RUN_UI_TESTS=true` pour exécuter aussi les cas marqués `ui`. Ils capturent les pages du
module dans cluster-admin, dans `tests/outputs/browser/screenshot/`.

`build-images.sh` exécute aussi un test rapide avec podman avant de construire l'image du
module. Il démarre le conteneur et vérifie la connexion, la liste des administrateurs, la
configuration de l'email, un redémarrage après un arrêt forcé, ainsi qu'une sauvegarde et une
restauration locales avec une somme de contrôle. Une vérification en échec arrête la
construction.

## Traductions

L'interface est traduite en anglais, français, italien, allemand, espagnol, portugais,
portugais du Brésil, basque et arabe, dans `ui/public/i18n/<lang>/translation.json`. Ce README
et les pages de `docs/` sont traduits en français, espagnol, italien et allemand, dans
`README.<lang>.md` et `docs/<lang>/`.
