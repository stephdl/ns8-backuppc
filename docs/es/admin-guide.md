# Guía de administración

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · **Español** · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Esta guía es para el administrador de NS8 que gestiona el módulo y añade equipos. Para el uso diario de la interfaz web, vea la [guía de usuario](user-guide.md). Para saber cómo funciona por dentro, vea la [arquitectura](architecture.md).

## Instalación

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

La salida devuelve el nombre de la instancia:

```json
{"module_id": "backuppc1", "image_name": "backuppc", "image_url": "ghcr.io/stephdl/backuppc:latest"}
```

Esta guía usa `backuppc1`. El módulo necesita Traefik en el nodo. Pide permiso para definir una ruta de Traefik y para leer los dominios de usuarios.

## Configuración

Abra el módulo en la interfaz de NS8 y después **Configuraciones**. Los mismos campos existen en la acción `configure-module`.

![La página Configuraciones](../images/settings.png)

| Etiqueta en Configuraciones | Campo de la API | Significado |
|---|---|---|
| Nombre de host de BackupPC (FQDN) | `host` | Nombre completo de la interfaz web, por ejemplo `backuppc.example.org`. Debe contener un punto. La acción falla con `domain_already_used_in_traefik` cuando otra ruta lo usa. |
| Request a Let's Encrypt certificate (solicitar un certificado Let's Encrypt) | `lets_encrypt` | `true` solicita un certificado Let's Encrypt. Necesita un nombre público que apunte al nodo. |
| Respaldar el pool de BackupPC | `backup_pool` | `true` añade el volumen `data` a la copia de seguridad del clúster. Desactivado por defecto. Vea [Copia de seguridad del clúster](#copia-de-seguridad-del-clúster). Si falta la clave, se conserva el valor guardado. |
| Elegir un dominio de usuarios o la autenticación básica | `ldap_domain` | `basic` para un usuario local, o el nombre de un dominio de usuarios para el inicio de sesión LDAP. |
| Nombre de usuario | `auth_user` | El usuario básico. Se usa solo con `basic`. |
| Contraseña | `auth_pass` | La contraseña del usuario básico. Se usa solo con `basic`. En modo básico, un valor vacío conserva la contraseña guardada. |
| Grupo de administradores | `admin_group` | Un grupo del dominio de usuarios. Sus miembros son administradores de BackupPC. Solo LDAP. |
| no está en la página | `admin_email` | La dirección que recibe las alertas de BackupPC. |
| no está en la página | `http2https` | Se ignora. Se mantiene para los clientes antiguos de la API. HTTP siempre se redirige a HTTPS. |

Algunos detalles:

- La API exige `host`, `lets_encrypt`, `ldap_domain`, `auth_pass` y `auth_user`. En modo LDAP, envíe cadenas vacías en `auth_user` y `auth_pass`. En modo básico, `auth_user` debe tener un valor. `auth_pass` también debe tener un valor, salvo que ya haya una contraseña guardada: un `auth_pass` vacío la conserva.
- En una instalación nueva, un `admin_group` ausente se convierte en `domain admins`. En una instancia existente, una clave ausente conserva el valor guardado. Una cadena vacía significa los administradores heredados, vea [Administradores](#administradores).
- `admin_email` no está en la página Configuraciones. Defínalo con la API. Un valor vacío deja `$Conf{EMailAdminUserName}` como está, así que no anula una dirección definida antes. Para volver al valor predeterminado, ponga `$Conf{EMailAdminUserName}` en `backuppc` a mano, con `runagent -m backuppc1 podman exec backuppc-app backuppc-set-conf EMailAdminUserName backuppc`. Si falta la clave, se conserva el valor guardado.
- La página Configuraciones envía solo `host`, `lets_encrypt`, `ldap_domain`, `auth_user`, `auth_pass`, `admin_group` y `backup_pool`. Nunca muestra la contraseña guardada, y un campo vacío la conserva. Guardar la página nunca cambia `admin_email`.

Ejemplo con un dominio de usuarios LDAP:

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

Vuelva a leer la configuración con:

```sh
api-cli run get-configuration --agent module/backuppc1
```

La respuesta también enumera los dominios de usuarios que puede elegir, en `user_domains_list`. Nunca devuelve `auth_pass`.

El módulo guarda `auth_pass` en `state/secrets/auth.env`, con modo 0600, no en el entorno del módulo ni en Redis. La copia de seguridad del clúster del módulo contiene este archivo, así que una restauración conserva la contraseña básica.

## Inicio de sesión: LDAP o básico

Apache pide un inicio de sesión antes de que BackupPC muestre nada. No hay ninguna página anónima.

**LDAP.** Elija un dominio de usuarios en `ldap_domain`. Los usuarios inician sesión con su nombre de usuario y su contraseña del dominio. El nombre de usuario es el `uid` en un dominio OpenLDAP y `sAMAccountName` en Active Directory. Solo pueden iniciar sesión las entradas de clase `person`. Las mayúsculas y minúsculas del nombre no importan: BackupPC ve el nombre tal como está guardado en LDAP. El módulo encuentra el servidor LDAP por sí mismo, vea la [detección](architecture.md#detección-de-ldap). Cada cambio del dominio de usuarios provoca un reinicio de los servicios del módulo.

**Básico.** Elija `basic`. Un solo usuario, definido por `auth_user` y `auth_pass`, inicia sesión. La contraseña se guarda como un hash bcrypt en el contenedor. Use el modo básico en un sitio pequeño, o para una primera prueba. Tiene una sola cuenta, así que un administrador ve todos los equipos.

## Administradores

Un administrador ve todos los equipos y toda la configuración. El módulo escribe `$Conf{CgiAdminUsers}` en cada arranque del contenedor. La lista depende del inicio de sesión:

- LDAP con `admin_group` definido: los miembros de ese grupo, y nadie más. Si el grupo no existe o está vacío, solo queda `backuppc`.
- LDAP sin `admin_group` (vacío): el valor `backuppc administrator`, como en las versiones antiguas. BackupPC lo lee como dos nombres, así que los usuarios `backuppc` y `administrator` son administradores. Los nombres se comparan sin distinguir mayúsculas, así que la cuenta `Administrator` de Active Directory también es administrador. Defina `admin_group` para evitarlo.
- Básico: `backuppc` y `auth_user`.

Los miembros del grupo se leen cuando arranca el servicio, y cada hora mediante la unidad `backuppc-admins.timer`. No hace falta reiniciar. Las copias en curso continúan. Para aplicar un cambio de inmediato:

```sh
runagent -m backuppc1 systemctl --user start backuppc-admins.service
```

El grupo se lee con estas reglas:

- En OpenLDAP el grupo es un `posixGroup` que se busca por su `cn`. En Active Directory es un `group` que se busca por su `sAMAccountName`.
- En Active Directory, los grupos anidados y los equipos se omiten.
- Un miembro cuyo nombre contiene un espacio en blanco se omite, con un aviso en el journal. La lista se separa por espacios, así que "John Smith" convertiría a "John" en administrador.
- Si no se puede contactar con el servidor LDAP, se mantiene la última lista conocida.

Los nombres se comparan sin distinguir mayúsculas, y solo coinciden nombres completos. En modo LDAP con un grupo, las ediciones manuales de `$Conf{CgiAdminUsers}` se sustituyen en la siguiente actualización de la lista. En los demás modos, los nombres que usted añade a mano se conservan. Un valor `*` puesto a mano, que significa todo el mundo, también se conserva, salvo cuando se usa un grupo.

## Permisos por equipo

Un usuario que no es administrador ve solo los equipos de los que es propietario. Un equipo tiene dos campos de propiedad en la lista de hosts de BackupPC (**Edit Hosts** (editar hosts), solo administradores):

- `user`: el propietario. Un nombre.
- `moreUsers`: más usuarios, separados por comas. Tienen los mismos permisos que el propietario.

Los nombres deben coincidir con el nombre de inicio de sesión. Las mayúsculas y minúsculas no importan. El módulo aplica un parche para esto, así que `doe` nunca se confunde con `john.doe`.

![La lista de hosts](../images/host-list.png)

## Alertas y correo

BackupPC envía las alertas a `$Conf{EMailAdminUserName}`, definido por `admin_email`. Envía correos sobre las copias que faltan al propietario del equipo. Con un inicio de sesión LDAP, `$Conf{EMailUserDestDomain}` pasa a ser `@` seguido del dominio de usuarios, pero solo si estaba vacío. Así, el propietario `alice` recibe el correo en `alice@example.org`.

El contenedor envía el correo mediante `msmtp`, con el smarthost del clúster. El módulo lee el smarthost en cada arranque del contenedor. Cuando cambia el smarthost, los servicios se reinician en unos segundos y el contenedor genera un nuevo `/etc/msmtprc`. El remitente es el nombre de usuario del smarthost cuando parece una dirección. Si no, es `backuppc@` seguido del nombre del nodo. El remitente definido en BackupPC (`EMailFromUserName`) no cambia esto.

Pruebe el correo desde el nodo. Sustituya la dirección por un buzón que pueda leer:

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app /usr/local/BackupPC/bin/BackupPC_sendEmail -u admin@example.org
```

El comando imprime una línea y termina con 0:

```
Sending test email using /usr/sbin/sendmail -t -f backuppc
```

No le dice que el correo haya salido. Mire en el buzón, o en el registro del servidor de correo. El correo tiene el asunto `BackupPC test email`. El remitente es `backuppc@node1.example.org`, con el nombre del nodo, porque el smarthost no tiene usuario. `msmtp` sustituye el `-f backuppc` de la línea anterior. Un nodo del clúster puede enviar a través del módulo de correo de NS8 sin inicio de sesión.

## Copia de seguridad del clúster

El módulo forma parte de la copia de seguridad del clúster de NS8. Esta guarda el entorno del módulo y tres volúmenes: `conf`, `home` y `logs`. También guarda `data` cuando **Respaldar el pool de BackupPC** está activado.

- `conf` contiene `config.pl`, la lista de hosts y la configuración de cada host.
- `home` contiene las claves SSH de BackupPC. Los equipos que confían en ellas siguen funcionando después de una restauración.
- `logs` contiene los registros de BackupPC.
- `data` contiene las propias copias de seguridad, el pool. No se guarda por defecto, porque puede hacer que la copia de seguridad del clúster sea demasiado grande.

Para guardar el pool, active **Respaldar el pool de BackupPC** en Configuraciones, o envíe `backup_pool: true` a `configure-module`. Está desactivado en una instalación nueva y después de una actualización. Cuando está activado, el módulo detiene BackupPC al principio de cada copia de seguridad del clúster y lo arranca de nuevo al final. BackupPC vuelve a arrancar incluso cuando la copia de seguridad del clúster falla. Una copia de BackupPC que se esté ejecutando en ese momento se corta. BackupPC la marca como parcial y la vuelve a ejecutar más tarde. Con un pool grande, BackupPC permanece detenido durante toda la copia de seguridad del clúster. Si usted mismo detuvo BackupPC, la copia de seguridad del clúster lo deja detenido.

Una restauración recupera:

- la configuración: nombre de host, modo de inicio de sesión, usuario y contraseña básicos, grupo de administradores y dirección de alertas,
- la lista de hosts y la configuración de cada equipo,
- `config.pl`, y las claves SSH con `known_hosts`. Un equipo que confiaba en las claves antiguas acepta el módulo restaurado sin ningún cambio,
- el pool y el historial de copias, solo si la opción del pool estaba activada cuando se hizo la copia. La opción vuelve a estar activada después de la restauración.

Sin el pool, una restauración no recupera el historial de copias. El pool empieza vacío, las páginas de los hosts dicen `This PC has never been backed up!!`, y el resumen muestra los equipos como hosts sin copias. La página de un equipo puede mostrar todavía su antigua línea de estado, por ejemplo `idle (restore done)` con una fecha antigua. Viene del archivo de estado del volumen `logs`.

Cuando restaura en un nodo donde la instancia original sigue en ejecución, la nueva instancia tiene el mismo nombre de host. Entonces las dos responden a ese nombre en Traefik. Cambie antes el nombre de host de una de ellas en Configuraciones, o elimine la original.

Active la opción del pool, o haga una copia del volumen `data` con otra herramienta, si necesita el historial después de perder el disco.

Una restauración, una clonación y un traslado desactivan Let's Encrypt, porque el DNS puede seguir apuntando al nodo antiguo. Actívelo de nuevo en Configuraciones cuando el nombre de host apunte al nuevo.

## Actualización

Actualice desde el Centro de Software, o con `update-module`. La actualización:

- elimina la antigua clave `DOCKER_BACKUPPC_IMAGE` de la imagen anterior,
- activa la redirección a HTTPS cuando una instalación antigua la tenía desactivada,
- reinicia los servicios,
- habilita la actualización horaria de administradores en las instalaciones que no la tenían.

El primer arranque de una versión nueva de BackupPC ejecuta `configure.pl`, que reescribe `config.pl` en el volumen `conf`. No hay vuelta atrás. Haga una copia de seguridad del módulo antes de actualizar.

## Desinstalación

```sh
remove-module --no-preserve backuppc1
```

`--no-preserve` también borra los volúmenes, así que las copias de seguridad se pierden. El comando elimina también la ruta de Traefik.

## Añadir un equipo Linux (rsync sobre SSH)

BackupPC inicia sesión como `root` en el equipo con una clave SSH y después ejecuta `rsync`. Hace falta root para leer todos los archivos y para restaurarlos con sus propietarios.

En los ejemplos:

- la instancia de BackupPC es `backuppc1`,
- el equipo es `linux-pc1`, con la dirección `192.0.2.10`,
- su propietario es `alice`.

**Antes de empezar.** El equipo necesita `sshd` y `rsync`, y el nodo debe llegar al puerto 22 del equipo. El inicio de sesión de root debe aceptar una clave. En la mayoría de las distribuciones es el valor predeterminado (`PermitRootLogin prohibit-password`).

**1. Lea la clave pública de BackupPC.** El módulo crea una clave ed25519 y una clave RSA en su primer arranque.

```sh
runagent -m backuppc1 podman exec backuppc-app cat /home/backuppc/.ssh/id_ed25519.pub
```

La respuesta es una línea, del tipo `ssh-ed25519 AAAAC3...example backuppc@backuppc`.

**2. Autorice la clave en el equipo.** En `linux-pc1`, como root, sustituya el texto por la línea del paso 1:

```sh
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo 'ssh-ed25519 AAAAC3...example backuppc@backuppc' >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
```

**3. Pruebe el inicio de sesión desde BackupPC.** BackupPC ejecuta `ssh` como el usuario `backuppc`. Este paso también registra la clave de host del equipo. Sin él, la primera copia de seguridad falla.

```sh
runagent -m backuppc1 podman exec -ti -u backuppc backuppc-app ssh -o StrictHostKeyChecking=accept-new root@192.0.2.10 whoami
```

La última línea de la respuesta debe ser `root`, sin petición de contraseña. Antes de ella ve `Warning: Permanently added '192.0.2.10' (ED25519) to the list of known hosts.` Con un `sshd` antiguo también puede ver algunas líneas que empiezan por `** WARNING: connection is not using a post-quantum key exchange algorithm`. Este ruido es normal. La copia de seguridad funciona con él.

**4. Compruebe que rsync se ejecuta en el equipo.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app ssh root@192.0.2.10 rsync --version
```

La primera línea muestra la versión de rsync, por ejemplo `rsync  version 3.2.7  protocol version 31`.

**5. Añada el equipo.** Inicie sesión en BackupPC como administrador. Haga clic en **Edit Hosts**. La tabla tiene las columnas `host`, `dhcp`, `user` y `moreUsers`. Haga clic en **Add** (añadir) y rellene:

- `host`: `linux-pc1`
- `dhcp`: déjelo sin marcar
- `user`: `alice`. Debe ser un nombre de inicio de sesión que exista.
- `moreUsers`: vacío

Haga clic en **Save** (guardar). La línea `linux-pc1	0	alice` aparece en `/etc/backuppc/hosts`.

**6. Defina la dirección y la transferencia.** Elija `linux-pc1` en **Select a host...** (seleccione un host) y haga clic en **Edit Config** (editar configuración). La página tiene cuatro pestañas: **Backup Settings** (opciones de copia de seguridad), **Email** (correo), **Schedule** (horario) y **Xfer** (transferencia). Cada ajuste tiene una casilla **Override** (reemplazar). Márquela, o el valor no cuenta para este equipo. Haga clic en **Save** antes de ir a otra pestaña.

- Pestaña **Xfer**, sección **Xfer Settings** (opciones de transferencia): marque **Override** en `XferMethod` y elija `rsync`. El valor predeterminado del módulo es `smb`, así que este cambio es necesario. La página se recarga y muestra la sección **Rsync Settings** (opciones de rsync).
- Pestaña **Xfer**, sección **Rsync Settings**: marque **Override** en `RsyncShareName`. El valor predeterminado es `/`. Sustitúyalo por la carpeta que quiere guardar, por ejemplo `/home`. Haga clic en **Add** para añadir más carpetas.
- Pestaña **Backup Settings**, sección **Client Lookup** (búsqueda del cliente): marque **Override** en `ClientNameAlias`, haga clic en **Add** y escriba `192.0.2.10`.

La configuración se guarda en `/etc/backuppc/pc/linux-pc1.pl` en el contenedor (volumen `conf`).

Si el nombre `linux-pc1` se resuelve en DNS, `ClientNameAlias` no es necesario. Defínalo de todos modos: un nombre que se resuelve a otra dirección envía la copia de seguridad al sitio equivocado.

**7. Lance la primera copia completa.** Seleccione `linux-pc1` y haga clic en **Start Full Backup** (iniciar copia de seguridad completa). Una página pregunta **Are you sure?** (¿está seguro?). Haga clic otra vez en **Start Full Backup**. Abra la página del host después de unos minutos.

![El resumen de un equipo](../images/host-summary.png)

La copia de seguridad funciona cuando la página del host dice `Last status is state "idle" (done)`, y la tabla **Backup Summary** (resumen de copia de seguridad) tiene una línea de tipo `full` con `0` en la columna `#Xfer errs`. El `LOG file` del equipo contiene una línea como esta:

```
full backup 0 complete, 1049 files, 2304751549 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)
```

El `XferLOG` tiene la línea `Done: 0 errors, ...` en el medio, y `DoneGen: 0 errors, ...` cerca del final.

**Errores frecuentes.**

- `host not found`: el nombre no se resuelve desde el contenedor. Ponga en `ClientNameAlias` la dirección IP, o corrija el DNS del nodo.
- `no ping response`: BackupPC hace ping al equipo antes de empezar. El ping funciona desde el contenedor por defecto. Permita ICMP en el equipo, o ponga `PingCmd` en `/bin/true` para él.
- `Permission denied (publickey)`: la clave no está en `/root/.ssh/authorized_keys`, o `sshd` rechaza a root. Compruebe los permisos de archivo del paso 2 y `PermitRootLogin`.
- `Host key verification failed`: no se hizo el paso 3, o la clave de host del equipo cambió. Elimine la línea antigua de `/home/backuppc/.ssh/known_hosts` y ejecute otra vez el paso 3.
- `rsync: command not found`: instale `rsync` en el equipo.
- La copia falla o no guarda nada de un recurso compartido: una carpeta de `RsyncShareName` no existe en el equipo, o está mal escrita. Compruebe cada entrada en el equipo y lea el `XferLOG` de la copia fallida para ver el error de rsync. El mensaje de BackupPC para este caso no se registró.
- Tiempo de espera agotado o `No route to host`: un cortafuegos bloquea el puerto 22 entre el nodo y el equipo.

macOS funciona igual, con rsync sobre SSH. Active **Remote Login** (sesión remota) en los ajustes del sistema. BackupPC inicia sesión como `root`, y macOS rechaza por defecto el SSH de root, así que root debe aceptar la clave de BackupPC para SSH, como en el procedimiento de Linux. Esto no se ejecutó en un Mac.

## Añadir un equipo Windows (SMB)

BackupPC lee los archivos mediante el uso compartido de archivos de Windows, con `smbclient`. No hay que instalar ningún programa en el equipo. Los pasos se ejecutaron en Windows 11 con BackupPC 4.4.0.

En los ejemplos el equipo es `win-pc1`, con la dirección `192.0.2.20`, y su propietario es `alice`.

**1. Prepare Windows.** Cree una cuenta para BackupPC, una carpeta y un recurso compartido. Ejecute esto en un PowerShell abierto como administrador:

```powershell
New-LocalUser -Name backuppc -Password (ConvertTo-SecureString '<password>' -AsPlainText -Force) -PasswordNeverExpires -AccountNeverExpires
New-Item -ItemType Directory C:\Users\Public\Documents\demo
New-SmbShare -Name demo -Path C:\Users\Public\Documents\demo -ReadAccess backuppc
icacls C:\Users\Public\Documents\demo /grant "backuppc:(OI)(CI)R"
```

La última línea es necesaria. El permiso en el recurso compartido no basta: sin el permiso en la propia carpeta, la copia de seguridad se detiene con `NT_STATUS_ACCESS_DENIED`. Una cuenta local normal sirve, no hace falta que sea administrador.

El nodo debe llegar al puerto 445 del equipo. En un perfil de red de Windows 11 de tipo Public (pública), la regla **File and Printer Sharing (restrictive) (SMB-In)** (compartir archivos e impresoras, restrictiva, SMB de entrada) está activada y responde a un nodo de la misma subred. Un nodo de otra subred necesita su propia regla.

**2. Pruebe el recurso compartido desde BackupPC.**

```sh
runagent -m backuppc1 podman exec -u backuppc backuppc-app smbclient -L //192.0.2.20 -U backuppc
```

Introduzca la contraseña cuando se la pida. La lista de recursos debe mostrar `demo`:

```
	Sharename       Type      Comment
	---------       ----      -------
	ADMIN$          Disk      Remote Admin
	C$              Disk      Default share
	demo            Disk
	IPC$            IPC       Remote IPC
SMB1 disabled -- no workgroup available
```

La última línea es normal.

**3. Añada el equipo.** En BackupPC, **Edit Hosts**, **Add**: `host` `win-pc1`, `user` `alice`. **Save**.

**4. Defina la transferencia.** Elija `win-pc1` en **Select a host...** y después **Edit Config**. Marque **Override** en cada ajuste, y haga clic en **Save** antes de cambiar de pestaña.

- Pestaña **Xfer**, `XferMethod`: `smb`. Este ya es el valor predeterminado del módulo.
- Pestaña **Xfer**, `SmbShareName`: sustituya el valor predeterminado `C$` por `demo`.
- Pestaña **Xfer**, `SmbShareUserName`: `backuppc`
- Pestaña **Xfer**, `SmbSharePasswd`: la contraseña de esa cuenta
- Pestaña **Backup Settings**, `ClientNameAlias`: `192.0.2.20`

**5. Lance la primera copia completa.** **Start Full Backup** y confirme. Compruebe la página del host como en Linux. El `LOG file` muestra `full backup 0 complete, 3 files, ... 0 xferErrs (0 bad files, 0 bad shares, 0 other)`.

Un primer intento fallido deja una copia de tipo `partial`. Es normal. El siguiente intento la reutiliza.

**Errores frecuentes.** BackupPC los muestra en el `LOG file` y en el `XferLOG`, y el estado del host pasa a `idle (backup failed)`.

- `host not found`: use `ClientNameAlias`. Un nombre también puede resolverse a una dirección equivocada a través del dominio de búsqueda del nodo.
- `Got fatal error during xfer (session setup failed: NT_STATUS_LOGON_FAILURE)`: el nombre de usuario o la contraseña son incorrectos.
- `Got fatal error during xfer (tree connect failed: NT_STATUS_BAD_NETWORK_NAME)`: el nombre del recurso compartido es incorrecto. Liste los recursos con el paso 2.
- `Got fatal error during xfer (NT_STATUS_ACCESS_DENIED listing \*)`: la cuenta no tiene permiso de lectura en la carpeta. Ejecute la línea `icacls` del paso 1.
- `Got fatal error during xfer (No files dumped for share demo)`: el nodo no llega al puerto 445: un cortafuegos lo bloquea. El paso 2 muestra la causa real: `Connection to 192.0.2.20 failed (Error NT_STATUS_IO_TIMEOUT)`.

## Añadir un equipo Windows (rsyncd)

Un demonio rsync se ejecuta en el equipo. Necesita un programa en Windows, pero ninguna cuenta de Windows en el momento de la copia. Los pasos se ejecutaron en Windows 11 con BackupPC 4.4.0 y cygwin-rsyncd 3.2.3.1.

En los ejemplos el equipo es `win-pc2`, con la dirección `192.0.2.20`. El nodo tiene la dirección `192.0.2.10`. El propietario es `alice`.

**1. Instale el demonio.** Use el instalador del proyecto BackupPC, [cygwin-rsyncd](https://github.com/backuppc/cygwin-rsyncd), versión 3.2.3.1. El archivo es `cygwin-rsyncd-3.2.3.1_installer.exe`. No tiene firma de código, así que Windows SmartScreen le avisa si lo arranca con doble clic. Para instalarlo sin ventana, en un PowerShell abierto como administrador:

```powershell
Start-Process -FilePath .\cygwin-rsyncd-3.2.3.1_installer.exe -ArgumentList '/S' -Wait
Get-Service RsyncServer
```

El instalador pone los archivos en `C:\rsyncd` y arranca el servicio `RsyncServer`, configurado para arrancar automáticamente. No crea ninguna regla de cortafuegos.

**2. Configure el demonio.** El archivo del instalador `C:\rsyncd\rsyncd.conf` tiene un módulo `[cDrive]` con `auth users = UUU` y `hosts allow = 192.1.1.100, 192.1.1.101`. Sustituya el módulo por el suyo, por ejemplo:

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

`hosts allow` debe contener la dirección del nodo. Si no, la copia de seguridad falla con `@ERROR: access denied`. `read only = true` basta para las copias de seguridad. Use `false` si quiere restaurar archivos en este equipo.

Añada el usuario a `C:\rsyncd\rsyncd.secrets`, como una línea `backup:<password>`. El archivo del instalador contiene solo comentarios. Después reinicie el servicio:

```powershell
Restart-Service RsyncServer
```

**3. Abra el puerto 873.** El paso del cortafuegos es necesario. Sin él la copia de seguridad se queda colgada y no da ningún error.

```powershell
New-NetFirewallRule -DisplayName 'rsyncd BackupPC' -Direction Inbound -Protocol TCP -LocalPort 873 -RemoteAddress 192.0.2.10 -Action Allow
```

**4. Añada el equipo.** En BackupPC, **Edit Hosts**, **Add**: `host` `win-pc2`, `user` `alice`. **Save**.

**5. Defina la transferencia.** Elija `win-pc2`, **Edit Config**. Marque **Override** en cada ajuste, y haga clic en **Save** antes de cambiar de pestaña.

- Pestaña **Xfer**, `XferMethod`: `rsyncd`. La página se recarga y muestra la sección **Rsyncd Settings** (opciones de rsyncd).
- Pestaña **Xfer**, `RsyncShareName`: sustituya el valor predeterminado `/` por `docs`.
- Pestaña **Xfer**, `RsyncdUserName`: `backup`
- Pestaña **Xfer**, `RsyncdPasswd`: la contraseña del archivo de secretos
- Pestaña **Backup Settings**, `ClientNameAlias`: `192.0.2.20`. Defínalo antes de la primera copia, o BackupPC prueba primero con el nombre `win-pc2`.

`RsyncdClientPort` se queda en `873`.

**6. Lance la primera copia completa.** **Start Full Backup** y confirme. El `LOG file` muestra `full backup 0 complete, 3 files, 59 bytes, 0 xferErrs (0 bad files, 0 bad shares, 0 other)`. En `C:\rsyncd\rsyncd.log` ve `rsync allowed access on module docs from ... (192.0.2.10)`.

**Errores frecuentes.** El texto que sigue a `@ERROR` está en el `XferLOG`. Léalo con `BackupPC_zcat`, como el usuario `backuppc`.

- `host not found`: use `ClientNameAlias`.
- `@ERROR: access denied to docs from ... (192.0.2.10)`, después `rsync error: error starting client-server protocol (code 5)` y `Got fatal error during xfer (No files dumped for share docs)`: `hosts allow` en `rsyncd.conf` no contiene la dirección del nodo.
- `@ERROR: auth failed on module docs`: el usuario o la contraseña no coinciden con el archivo de secretos.
- `@ERROR: Unknown module 'docz'`: `RsyncShareName` no coincide con el nombre del módulo en `rsyncd.conf`.
- No hay error y el host se queda en `backup in progress`: un cortafuegos bloquea el puerto 873. rsync espera hasta 20 horas. Compruebe desde el nodo con `nc -zv 192.0.2.20 873` y después detenga la copia con **Stop/Dequeue Backup** (detener o quitar de la cola la copia).

## Solución de problemas

Compruebe los servicios:

```sh
runagent -m backuppc1 systemctl --user status backuppc.service backuppc-app.service
```

Lea los registros, como root en el nodo. Apache y BackupPC escriben en el journal del módulo:

```sh
journalctl -t backuppc1 -n 100
```

Abra una shell en el contenedor, o una shell como el usuario del módulo:

```sh
runagent -m backuppc1 podman exec -ti backuppc-app sh
runagent -m backuppc1
```

Problemas habituales:

- **La página responde 401 o vuelve siempre al inicio de sesión.** En modo LDAP, compruebe que se puede contactar con el dominio de usuarios y que el usuario es una entrada de clase `person`. En modo básico, guarde otra vez la página Configuraciones.
- **Un usuario inicia sesión pero no ve ningún equipo.** El nombre de inicio de sesión debe coincidir con `user` o `moreUsers` del equipo. Compruebe la lista de hosts.
- **Un usuario debería ser administrador pero no lo es.** Compruebe `admin_group`, ejecute a mano `backuppc-admins.service` y busque `Group ... not found` en el journal.
- **No llega el correo.** Configure el smarthost del clúster y ejecute la prueba de correo anterior.
- **El primer arranque tarda un rato.** El contenedor crea una clave RSA de 4096 bits y corrige los propietarios de los volúmenes. El módulo espera hasta 120 segundos.
- **Guardar la configuración falla con `domain_already_used_in_traefik`.** Otra ruta usa ese nombre. Elija otro `host`.
