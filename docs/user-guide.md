# User guide

**English** · [Français](fr/user-guide.md) · [Español](es/user-guide.md) · [Italiano](it/user-guide.md) · [Deutsch](de/user-guide.md)

This guide is for the person who owns a computer saved by BackupPC. Your administrator gives you the address of the server, for example `https://backuppc.example.org`, and your login.

BackupPC saves your computer by itself, at the times the administrator chose. You can also start a backup by hand, look at your saved files, and get them back. You see only your own computers. Nobody else sees them, except the administrators.

## Log in

Open the address in a browser. The browser asks for a user name and a password. Use your usual network login, the one of your company. Case does not matter in the user name.

After the login you see the list of your computers. If it is empty, the administrator has not linked your name to a computer yet. Ask them.

## See your computers

Select a computer in the list, at the top left. The page of the computer says `This PC is used by` and your name. It shows:

- the state of the computer, for example `Last status is state "idle" (done)`, or a backup in progress,
- the **Backup Summary** table: the backup number, the type (`full` or `incr`), the start date, the duration and the age in days,
- the **Xfer Error Summary**, with the column `#Xfer errs`,
- links: `Browse backups`, `LOG file` and `Edit Config`.

![The page of a computer, as its owner sees it](images/owner-host-summary.png)

A **full** backup copies everything. An **incr** backup copies only what changed since the last one, so it is faster. Both let you restore the whole computer as it was that day.

As the owner you get the buttons **Start Incr Backup**, **Start Full Backup** and **Stop/Dequeue Backup**, and the links `Browse backups`, `LOG file`, `LOG files` and `Edit Config` for your computer. You can change the settings of your own computer with `Edit Config`. The server pages of the administrators are not for you: **Edit Hosts**, **Admin Options**, the server `LOG file` and the queues answer `Only privileged users can ...`.

If you open a computer that is not yours, the page says `Only privileged users can view information about host` and the name of the computer. If you own no computer, the host list is empty.

## Start a backup by hand

1. Select your computer.
2. Click **Start Full Backup**. After a first backup exists, **Start Incr Backup** is there too, for a quick backup.
3. A page asks **Are you sure?**. Click **Start Full Backup** again, or **Start Incr Backup** if you chose that.
4. Open the page again after a few minutes. The computer must be on and reachable.

The page shows `Backup requested on` your computer, and the backup appears in the list when it ends. To stop one, click **Stop/Dequeue Backup**.

## Browse your backups

1. Select your computer.
2. Click **Browse backups**.
3. Under **Select the backup you wish to view**, choose a backup. The page says `You are browsing backup #0`.
4. Click the folders to go down the tree.

The page shows the files as they were on the day of the backup.

![Browse a backup](images/browse.png)

## Restore files

1. Browse the backup as above.
2. Tick the files or the folders to restore.
3. Click **Restore selected files**.
4. The page **Restore Options** offers three ways to get them back.

![The restore page](images/restore.png)

**Option 1, Direct Restore.** BackupPC writes the files back on your computer. Fill in the computer, the share, and the folder below the share, then click **Start Restore**. A page asks **Are you sure?**: click **Restore**. The page fills in the folder for you, with the common folder of the files you ticked, for example `/skel` in the picture. Keep this value to restore in place: the files go back to the folder they came from, and replace files with the same name. To restore somewhere else, change the folder. It is relative to the share, so share `/home` with the folder `/restored` writes to `/home/restored`. Do not empty the field: the files would go up one level, to the wrong place. The computer must be on.

**Option 2, Download Zip archive.** Click **Download Zip File**. Your browser saves a zip file, for example `restore_linux-pc1_2026-12-20.zip`. Unpack it where you want. This works even if the computer is off, and it never changes your files.

**Option 3, Download Tar archive.** The same, as a tar file, with **Download Tar File**.

If you are not sure, download the zip first. It is the safe choice.

As an owner you see all three options on your own computers.

## When something goes wrong

- The backup list shows errors: open the **XferLOG** link of the backup and send it to your administrator.
- The last backup is old: the computer was probably off at the times of the backups. Start one by hand.
- You see no computer, or too few: ask the administrator to check your name in the host list.
