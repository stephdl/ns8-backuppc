# Arquitectura

[English](../architecture.md) · [Français](../fr/architecture.md) · **Español** · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Cómo funciona ns8-backuppc por dentro. Para el uso diario del módulo, vea la [guía de administración](admin-guide.md).

## Visión general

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

El módulo tiene un pod, `backuppc`, con un contenedor, `backuppc-app`. El pod publica el puerto 80 solo en `127.0.0.1:TCP_PORT`. Traefik es la única entrada. NS8 asigna `TCP_PORT` (`org.nethserver.tcp-ports-demand=1`).

El pod usa `slirp4netns` con `allow_host_loopback`. Añade el nombre `accountprovider` para `10.0.2.2`, que es el nodo visto desde el pod.

## Imágenes

`build-images.sh` produce dos imágenes:

- `ghcr.io/stephdl/backuppc`: la imagen del módulo. Contiene `imageroot/` (acciones, unidades, programas auxiliares) y la interfaz compilada.
- `ghcr.io/stephdl/backuppc-app`: el contenedor de BackupPC, construido a partir de `backuppc-app/Containerfile`.

La imagen del módulo nombra a la otra en su etiqueta `org.nethserver.images`. NS8 la guarda como `BACKUPPC_APP_IMAGE` en el entorno del módulo.

La imagen del contenedor se construye sobre Alpine 3.25. Una etapa de compilación compila BackupPC-XS 0.62 y rsync-bpc 3.1.3.3, e instala BackupPC 4.4.0 y `Net::FTP::AutoReconnect`. La imagen final no tiene compilador. Añade Apache con `mod_authnz_ldap`, `msmtp`, `rsync`, el cliente OpenSSH, `smbclient`, `par2`, `rrdtool` y `s6-overlay`.

Se aplican dos parches a BackupPC:

- `0001-data-dumper.patch`: la corrección del proyecto original para `Data::Dumper` en la escritura de `configure.pl` y `config.pl`.
- `0002-cgi-permission.patch`: los administradores y los propietarios de hosts coinciden por nombre exacto, sin distinguir mayúsculas. El proyecto original comparaba una subcadena.

Antes de construir la imagen del módulo, `build-images.sh` ejecuta una prueba rápida en un contenedor nuevo. Vea [Pruebas](../../README.es.md#pruebas).

## Contenedor y servicios s6

El contenedor se ejecuta bajo s6-overlay (`/init`). Arranca como root, para corregir los propietarios de los volúmenes y arrancar Apache. BackupPC y los procesos de Apache se ejecutan como el usuario `backuppc` (uid y gid 1000).

Tres servicios s6:

- `init-backuppc` (oneshot): ejecuta `backuppc-init`. Lo prepara todo y después escribe `/run/backuppc-init.done`.
- `backuppc`: el demonio BackupPC, como `backuppc`. Espera a `init-backuppc`.
- `httpd`: Apache en primer plano. También espera a `init-backuppc`.

Si `init-backuppc` falla, el contenedor se detiene (`S6_BEHAVIOUR_IF_STAGE2_FAILS=2`). La espera no tiene límite de tiempo (`S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0`).

Lo que hace `backuppc-init`, en orden:

1. Crea las carpetas y corrige el propietario de `conf`, `logs` y `home`. No recorre el pool de `data`.
2. Borra un `config.ple` obsoleto que dejó la imagen antigua.
3. Define la zona horaria a partir de `TZ`.
4. Crea `id_rsa` (4096 bits) e `id_ed25519` en `/home/backuppc/.ssh` si faltan.
5. Ejecuta `configure.pl` de BackupPC. En cada arranque actualiza `config.pl` en el volumen `conf` cuando la versión ha cambiado.
6. Ejecuta `backuppc-set-admins`, que escribe `$Conf{CgiAdminUsers}`.
7. Define `$Conf{EMailAdminUserName}` a partir de `ADMIN_EMAIL`, si no está vacío. Con LDAP, pone `$Conf{EMailUserDestDomain}` en `@` y el dominio, solo si estaba vacío.
8. Escribe `/etc/msmtprc` a partir de las variables `SMTP_*`.
9. Escribe el archivo de autenticación que incluye Apache, `/etc/apache2/backuppc-auth.conf`: LDAP (`AuthLDAPURL` construida con las variables `LDAP_*`) o un archivo `htpasswd` con bcrypt para el modo básico.

Apache sirve BackupPC con `ScriptAlias /index.cgi` y `mod_cgi` en modo prefork. Sus registros van a stdout y stderr, así que llegan al journal.

Scripts auxiliares del contenedor:

- `backuppc-set-conf NAME VALUE [--if-equal CURRENT]`: define una cadena de una línea en `config.pl`.
- `backuppc-set-admins`: calcula la lista de administradores. Recuerda los nombres que escribió en `/etc/backuppc/.managed-admins`, así puede distinguir una edición manual de sus propios nombres.

## Volúmenes

| Volumen | En el contenedor | Contenido | En la copia de seguridad del clúster |
|---|---|---|---|
| `data` | `/var/lib/backuppc` | El pool de copias y las copias de seguridad de cada equipo | solo con `BACKUP_POOL` |
| `conf` | `/etc/backuppc` | `config.pl`, `hosts`, `pc/*.pl`, `.managed-admins` | sí |
| `home` | `/home/backuppc` | `.ssh`: claves y `known_hosts` de BackupPC | sí |
| `logs` | `/www/logs` | Registros de BackupPC | sí |

La lista de volúmenes guardados es `imageroot/etc/state-include.conf`. El archivo de entorno del módulo también se guarda. `data` está en esa lista, así que una restauración siempre monta el volumen del pool. `imageroot/etc/state-exclude.conf` lo deja fuera de la copia de seguridad salvo que `BACKUP_POOL` sea `True`. Vea [Hooks de la copia de seguridad del clúster](#hooks-de-la-copia-de-seguridad-del-clúster).

## Variables de entorno

El módulo guarda su configuración en `state/environment`. Las claves principales:

| Clave | La define | Significado |
|---|---|---|
| `TRAEFIK_HOST` | configure-module | Nombre de host de la interfaz web |
| `TRAEFIK_LETS_ENCRYPT` | configure-module | `True` o `False` |
| `TRAEFIK_HTTP2HTTPS` | configure-module | Siempre `True` |
| `LDAP_DOMAIN` | configure-module | El dominio de usuarios, o `basic` |
| `AUTH_METHOD` | configure-module | `BASIC` o `LDAP` |
| `AUTH_USER` | configure-module | El usuario básico |
| `ADMIN_GROUP` | configure-module | Grupo de administradores. Lo lee `discover-ldap`, no se pasa al contenedor |
| `ADMIN_EMAIL` | configure-module | Dirección de las alertas |
| `BACKUP_POOL` | configure-module | `True` incluye el volumen `data` en la copia de seguridad del clúster. Si falta, está desactivado. No se pasa al contenedor |
| `BACKUPPC_APP_IMAGE` | NS8 | Imagen del contenedor |
| `TCP_PORT` | NS8 | Puerto local de la ruta de Traefik |

La contraseña básica no está en el entorno, que el núcleo copia en Redis. `configure-module` la escribe en `state/secrets/auth.env` (`AUTH_PASS=...`, modo 0600, directorio 0700). `state-include.conf` incluye `state/secrets`, así que la copia de seguridad del clúster la contiene. La restauración y la clonación traen de vuelta el archivo, y después `configure-module` lo lee.

Otros archivos de `state/`, escritos por los programas auxiliares: `smarthost.env`, `discovery_ldap.env` y `timezone.env`.

La unidad `backuppc-app.service` pasa estas variables al contenedor: `AUTH_METHOD`, `AUTH_USER`, `LDAP_*`, `SMTP_*`, `BPC_ADMIN_USERS`, `ADMIN_EMAIL` y `TZ`. `AUTH_PASS` viene de `--env-file=state/secrets/auth.env`. Un `ExecStartPre` crea un archivo vacío cuando falta, porque podman falla si falta un archivo de entorno.

Las variables `LDAP_*` vienen de `discover-ldap`: `LDAP_HOST`, `LDAP_BIND_DN`, `LDAP_BIND_PW`, `LDAP_BASE_DN`, `LDAP_ATTRIBUTE` y `LDAP_SCOPE`. Las variables `SMTP_*` vienen de `discover-smarthost`.

## Unidades systemd

Todas las unidades se ejecutan en la sesión de usuario del módulo (`systemctl --user`).

| Unidad | Función |
|---|---|
| `backuppc.service` | Crea y arranca el pod. Tiene `Requires` sobre la unidad de la aplicación. |
| `backuppc-app.service` | Ejecuta el contenedor, con `podman run`. Tiene `BindsTo` sobre la unidad del pod. |
| `backuppc-admins.service` | Oneshot. Ejecuta `discover-ldap` y después `refresh-admins`. No hace nada si falta el contenedor o no ha terminado su inicialización. |
| `backuppc-admins.timer` | Arranca la unidad anterior cada hora (`OnCalendar=hourly`, `Persistent=true`). La habilita `configure-module`. |

Antes de que `backuppc-app.service` arranque el contenedor, ejecuta `discover-smarthost` (un fallo se ignora), `discover-ldap` y `expand-configuration`. Después del arranque ejecuta `wait-startup`, que espera hasta 120 segundos a `/run/backuppc-init.done`. La unidad tiene `TimeoutStartSec=300`. Añade la capacidad `NET_RAW`, para que BackupPC pueda hacer ping.

## Acciones

| Acción | Qué hace |
|---|---|
| `configure-module` | Comprueba que el nombre de host está libre en Traefik. Escribe el entorno. Vincula el dominio de usuarios. Define la ruta de Traefik (siempre con redirección a HTTPS). Habilita y reinicia `backuppc.service`, habilita el temporizador de administradores. |
| `get-configuration` | Devuelve la configuración y la lista de dominios de usuarios. Nunca devuelve `auth_pass`. |
| `get-health` | Devuelve el uso del disco que contiene el volumen `data`, en el almacenamiento predeterminado o en un volumen adicional. `disk` contiene `total`, `used`, `free`, `percent` y `mount`. `mount` es el punto de montaje del disco, como `/mnt/data`, solo para un volumen en un disco adicional. Es `null` para el almacenamiento predeterminado. Es `null` cuando el volumen no se puede leer. `stopped_by_backup` es `true` mientras la copia de seguridad del clúster mantiene BackupPC detenido. |
| `clone-module` | Ejecuta `configure-module` con la configuración de la instancia de origen. |
| `restore-module` | Copia la configuración del entorno guardado y después ejecuta `configure-module`. |
| `destroy-module` | Elimina la ruta de Traefik. |

La entrada de `configure-module` se valida con `validate-input.json`. La respuesta de `get-configuration`, con `validate-output.json`.

`update-module.d/` se ejecuta en cada actualización:

- `05remove_old_image_env`: elimina `DOCKER_BACKUPPC_IMAGE`.
- `07move_auth_pass`: mueve `AUTH_PASS` del entorno a `state/secrets/auth.env` y después lo elimina del entorno. Primero escribe el archivo, así que un fallo nunca pierde la contraseña. Una segunda ejecución no hace nada.
- `10force_https`: define otra vez la ruta de Traefik, con la redirección a HTTPS.
- `20restart`: reinicia los servicios y habilita el temporizador de administradores en las instalaciones antiguas.

## Hooks de la copia de seguridad del clúster

El núcleo ejecuta `bin/module-dump-state` antes de la copia de seguridad del clúster, y `bin/module-cleanup-state` después de una copia correcta. El núcleo mantiene el bloqueo `state/.module-backup.lock` durante toda la copia. Lee `state-exclude.conf` después de `module-dump-state`.

`module-dump-state` escribe otra vez `state-exclude.conf` a partir de `BACKUP_POOL`, en cada copia. Una actualización restablece el archivo original del módulo, que excluye `data`, y la siguiente copia lo escribe de nuevo. Con `BACKUP_POOL` desactivado, no detiene nada. Con la opción activada y `backuppc-app.service` activo:

1. escribe la marca `$XDG_RUNTIME_DIR/backuppc-stopped-by-backup`. No está en `state/`, que se guarda,
2. arranca una unidad de usuario transitoria con `systemd-run --user --collect`. La unidad ejecuta `flock` sobre el bloqueo de la copia y después `module-cleanup-state`. La copia se aborta si esta unidad no arranca, y no se detiene nada,
3. detiene `backuppc-app.service` y `backuppc.service`.

`module-cleanup-state` arranca `backuppc.service` y `backuppc-app.service` si existe la marca, y después elimina la marca. El núcleo no lo ejecuta cuando restic falla. El bloqueo se libera cuando la copia termina, bien o mal, así que la unidad transitoria lo ejecuta entonces. Después de una copia correcta, la segunda ejecución no encuentra ninguna marca y no hace nada. Si BackupPC ya estaba detenido, no se escribe ninguna marca y los hooks no lo arrancan.

## Eventos

- `user-domain-changed`: si el dominio es el del módulo, reinicia `backuppc.service`.
- `smarthost-changed`: reinicia los servicios del módulo, porque el contenedor lee `SMTP_*` solo al arrancar.

## Detección de LDAP

`bin/discover-ldap` pide al proveedor de cuentas el dominio de usuarios `LDAP_DOMAIN`. Escribe `discovery_ldap.env` con el bind DN, la contraseña, el base DN y el host. El host es siempre `ldap://10.0.2.2:PORT`, el proxy del proveedor de cuentas del nodo. El atributo de inicio de sesión es `uid` en un dominio OpenLDAP y `sAMAccountName` en Active Directory.

Si el dominio no está disponible, por ejemplo durante una restauración, escribe una configuración de reserva que no apunta a ningún sitio. El evento `user-domain-changed` la corrige cuando el dominio vuelve.

También lee los miembros de `ADMIN_GROUP` y los guarda en `BPC_ADMIN_USERS`. Vea [Administradores](admin-guide.md#administradores) para las reglas. Después `refresh-admins` ejecuta `backuppc-set-admins` en el contenedor en ejecución, sin reiniciarlo.

## Detección del smarthost

`bin/discover-smarthost` lee la configuración del smarthost del clúster en la réplica local de Redis. Escribe `state/smarthost.env`: host, puerto, usuario, contraseña, modo TLS y comprobación del certificado, y el nombre del nodo para el dominio del correo. El contenedor construye `/etc/msmtprc` con ellos. El remitente es el nombre de usuario del smarthost cuando contiene `@`. Si no, es `backuppc@` y el nombre del nodo.

Vea la [documentación del smarthost](https://nethserver.github.io/ns8-core/core/smarthost/) de NS8.
