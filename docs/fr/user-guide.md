# Guide de l'utilisateur

[English](../user-guide.md) · **Français** · [Español](../es/user-guide.md) · [Italiano](../it/user-guide.md) · [Deutsch](../de/user-guide.md)

Ce guide s'adresse à la personne qui possède un ordinateur sauvegardé par BackupPC. Votre administrateur vous donne l'adresse du serveur, par exemple `https://backuppc.example.org`, et vos identifiants.

BackupPC sauvegarde votre ordinateur tout seul, aux heures choisies par l'administrateur. Vous pouvez aussi lancer une sauvegarde à la main, consulter vos fichiers sauvegardés et les récupérer. Vous ne voyez que vos propres ordinateurs. Personne d'autre ne les voit, à part les administrateurs.

## Se connecter

Ouvrez l'adresse dans un navigateur. Le navigateur demande un nom d'utilisateur et un mot de passe. Utilisez vos identifiants réseau habituels, ceux de votre entreprise. La casse du nom d'utilisateur n'a pas d'importance.

Après la connexion, vous voyez la liste de vos ordinateurs. Si elle est vide, l'administrateur n'a pas encore associé votre nom à un ordinateur. Demandez-le-lui.

## Voir vos ordinateurs

Sélectionnez un ordinateur dans la liste, en haut à gauche. La page de l'ordinateur indique `This PC is used by` et votre nom. Elle affiche :

- l'état de l'ordinateur, par exemple `Last status is state "idle" (done)`, ou une sauvegarde en cours,
- le tableau **Backup Summary** (Résumé de la sauvegarde) : le numéro de la sauvegarde, le type (`full` ou `incr`), la date de démarrage, la durée et l'âge en jours,
- la section **Xfer Error Summary** (Résumé des erreurs de transfert), avec la colonne `#Xfer errs`,
- des liens : `Browse backups` (Explorer les sauvegardes), `LOG file` et `Edit Config` (Modifier la configuration).

![La page d'un ordinateur, telle que son propriétaire la voit](../images/owner-host-summary.png)

Une sauvegarde **full** (complète) copie tout. Une sauvegarde **incr** (incrémentielle) ne copie que ce qui a changé depuis la précédente, elle est donc plus rapide. Les deux vous permettent de restaurer tout l'ordinateur tel qu'il était ce jour-là.

En tant que propriétaire, vous avez les boutons **Start Incr Backup** (Démarrer la sauvegarde incrémentielle), **Start Full Backup** (Démarrer la sauvegarde complète) et **Stop/Dequeue Backup** (Arrêter/annuler la sauvegarde), ainsi que les liens `Browse backups`, `LOG file`, `LOG files` et `Edit Config` pour votre ordinateur. Vous pouvez modifier les réglages de votre propre ordinateur avec `Edit Config`. Les pages serveur des administrateurs ne sont pas pour vous : **Edit Hosts** (Modifier les machines), **Admin Options** (Options d'administration), le journal `LOG file` du serveur et les files d'attente répondent `Only privileged users can ...`.

Si vous ouvrez un ordinateur qui n'est pas à vous, la page indique `Only privileged users can view information about host` suivi du nom de l'ordinateur. Si vous ne possédez aucun ordinateur, la liste des machines est vide.

## Lancer une sauvegarde à la main

1. Sélectionnez votre ordinateur.
2. Cliquez sur **Start Full Backup**. Dès qu'une première sauvegarde existe, **Start Incr Backup** est aussi disponible, pour une sauvegarde rapide.
3. Une page demande **Are you sure?** (Êtes-vous certain ?). Cliquez à nouveau sur **Start Full Backup**, ou sur **Start Incr Backup** si vous aviez choisi celle-ci.
4. Rouvrez la page après quelques minutes. L'ordinateur doit être allumé et joignable.

La page indique `Backup requested on` suivi de votre ordinateur, et la sauvegarde apparaît dans la liste quand elle est terminée. Pour en arrêter une, cliquez sur **Stop/Dequeue Backup**.

## Parcourir vos sauvegardes

1. Sélectionnez votre ordinateur.
2. Cliquez sur **Browse backups** (Explorer les sauvegardes).
3. Sous **Select the backup you wish to view** (Choisissez la sauvegarde que vous désirez voir), choisissez une sauvegarde. La page indique `You are browsing backup #0`.
4. Cliquez sur les dossiers pour descendre dans l'arborescence.

La page montre les fichiers tels qu'ils étaient le jour de la sauvegarde.

![Parcourir une sauvegarde](../images/browse.png)

## Restaurer des fichiers

1. Parcourez la sauvegarde comme ci-dessus.
2. Cochez les fichiers ou les dossiers à restaurer.
3. Cliquez sur **Restore selected files** (Restaurer les fichiers sélectionnés).
4. La page **Restore Options** (Options de restauration) propose trois façons de les récupérer.

![La page de restauration](../images/restore.png)

**Option 1, Direct Restore** (restauration directe). BackupPC réécrit les fichiers sur votre ordinateur. Indiquez l'ordinateur, le partage et le dossier sous le partage, puis cliquez sur **Start Restore** (Démarrer la restauration). Une page demande **Are you sure?** : cliquez sur **Restore** (Restaurer). La page remplit le dossier pour vous, avec le dossier commun aux fichiers que vous avez cochés, par exemple `/skel` sur l'image. Gardez cette valeur pour restaurer sur place : les fichiers retournent dans le dossier d'où ils viennent, et remplacent les fichiers de même nom. Pour restaurer ailleurs, changez le dossier. Il est relatif au partage : le partage `/home` avec le dossier `/restored` écrit dans `/home/restored`. Ne videz pas le champ : les fichiers remonteraient d'un niveau, au mauvais endroit. L'ordinateur doit être allumé.

**Option 2, Download Zip archive** (télécharger une archive Zip). Cliquez sur **Download Zip File** (Télécharger le fichier Zip). Votre navigateur enregistre un fichier zip, par exemple `restore_linux-pc1_2026-12-20.zip`. Décompressez-le où vous voulez. Cela fonctionne même si l'ordinateur est éteint, et ne modifie jamais vos fichiers.

**Option 3, Download Tar archive** (télécharger une archive tar). La même chose, sous forme de fichier tar, avec **Download Tar File** (Télécharger le fichier Tar).

En cas de doute, téléchargez d'abord le zip. C'est le choix sûr.

En tant que propriétaire, vous voyez les trois options sur vos propres ordinateurs.

## Quand quelque chose ne va pas

- La liste des sauvegardes montre des erreurs : ouvrez le lien **XferLOG** (JournalXfer) de la sauvegarde et envoyez son contenu à votre administrateur.
- La dernière sauvegarde est ancienne : l'ordinateur était probablement éteint aux heures des sauvegardes. Lancez-en une à la main.
- Vous ne voyez aucun ordinateur, ou pas tous : demandez à l'administrateur de vérifier votre nom dans la liste des machines.
