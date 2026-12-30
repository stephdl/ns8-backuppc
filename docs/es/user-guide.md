# Guía de usuario

[English](../user-guide.md) · [Français](../fr/user-guide.md) · **Español** · [Italiano](../it/user-guide.md) · [Deutsch](../de/user-guide.md)

Esta guía es para la persona propietaria de un equipo del que BackupPC guarda copias de seguridad. Su administrador le da la dirección del servidor, por ejemplo `https://backuppc.example.org`, y sus datos de inicio de sesión.

BackupPC guarda su equipo automáticamente, en los momentos que eligió el administrador. Usted también puede lanzar una copia de seguridad a mano, mirar sus archivos guardados y recuperarlos. Solo ve sus propios equipos. Nadie más los ve, salvo los administradores.

## Iniciar sesión

Abra la dirección en un navegador. El navegador pide un nombre de usuario y una contraseña. Use su inicio de sesión de red habitual, el de su empresa. Las mayúsculas y minúsculas no importan en el nombre de usuario.

Después de iniciar sesión ve la lista de sus equipos. Si está vacía, el administrador todavía no ha asociado su nombre a ningún equipo. Pregúntele.

## Ver sus equipos

Seleccione un equipo en la lista, arriba a la izquierda. La página del equipo dice `This PC is used by` y su nombre. Muestra:

- el estado del equipo, por ejemplo `Last status is state "idle" (done)`, o una copia de seguridad en curso,
- la tabla **Backup Summary** (resumen de copia de seguridad): el número de copia, el tipo (`full` o `incr`), la fecha de inicio, la duración y la antigüedad en días,
- el **Xfer Error Summary** (resumen de errores de transferencia), con la columna `#Xfer errs`,
- enlaces: `Browse backups`, `LOG file` y `Edit Config`.

![La página de un equipo, tal como la ve su propietario](../images/owner-host-summary.png)

Una copia **full** (completa) copia todo. Una copia **incr** (incremental) copia solo lo que cambió desde la última, así que es más rápida. Las dos permiten restaurar el equipo entero tal como estaba ese día.

Como propietario tiene los botones **Start Incr Backup** (iniciar copia de seguridad incremental), **Start Full Backup** (iniciar copia de seguridad completa) y **Stop/Dequeue Backup** (detener o quitar de la cola la copia), y los enlaces `Browse backups`, `LOG file`, `LOG files` y `Edit Config` para su equipo. Puede cambiar la configuración de su propio equipo con `Edit Config`. Las páginas de servidor de los administradores no son para usted: **Edit Hosts** (editar hosts), **Admin Options** (opciones de administración), el `LOG file` del servidor y las colas responden `Only privileged users can ...`.

Si abre un equipo que no es suyo, la página dice `Only privileged users can view information about host` y el nombre del equipo. Si no tiene ningún equipo, la lista de hosts está vacía.

## Lanzar una copia de seguridad a mano

1. Seleccione su equipo.
2. Haga clic en **Start Full Backup**. Cuando ya existe una primera copia, también está **Start Incr Backup**, para una copia rápida.
3. Una página pregunta **Are you sure?** (¿está seguro?). Haga clic otra vez en **Start Full Backup**, o en **Start Incr Backup** si eligió esa.
4. Vuelva a abrir la página después de unos minutos. El equipo debe estar encendido y accesible.

La página muestra `Backup requested on` y su equipo, y la copia aparece en la lista cuando termina. Para detener una, haga clic en **Stop/Dequeue Backup**.

## Explorar sus copias de seguridad

1. Seleccione su equipo.
2. Haga clic en **Browse backups** (explorar copias de seguridad).
3. En **Select the backup you wish to view** (seleccione la copia que desea ver), elija una copia. La página dice `You are browsing backup #0`.
4. Haga clic en las carpetas para bajar por el árbol.

La página muestra los archivos tal como estaban el día de la copia.

![Explorar una copia de seguridad](../images/browse.png)

## Restaurar archivos

1. Explore la copia de seguridad como se indica arriba.
2. Marque los archivos o las carpetas que quiere restaurar.
3. Haga clic en **Restore selected files** (restaurar los archivos seleccionados).
4. La página **Restore Options** (opciones de restauración) ofrece tres formas de recuperarlos.

![La página de restauración](../images/restore.png)

**Opción 1, Direct Restore (restauración directa).** BackupPC vuelve a escribir los archivos en su equipo. Indique el equipo, el recurso compartido y la carpeta dentro del recurso, y haga clic en **Start Restore** (iniciar la restauración). Una página pregunta **Are you sure?**: haga clic en **Restore** (restaurar). La página rellena la carpeta por usted, con la carpeta común de los archivos marcados, por ejemplo `/skel` en la imagen. Conserve este valor para restaurar en el mismo sitio: los archivos vuelven a la carpeta de la que salieron y sustituyen a los archivos con el mismo nombre. Para restaurar en otro sitio, cambie la carpeta. Es relativa al recurso compartido, así que el recurso `/home` con la carpeta `/restored` escribe en `/home/restored`. No vacíe el campo: los archivos subirían un nivel, al sitio equivocado. El equipo debe estar encendido.

**Opción 2, Download Zip archive (descargar un archivo zip).** Haga clic en **Download Zip File** (descargar el zip). Su navegador guarda un archivo zip, por ejemplo `restore_linux-pc1_2026-12-20.zip`. Descomprímalo donde quiera. Funciona aunque el equipo esté apagado, y nunca cambia sus archivos.

**Opción 3, Download Tar archive (descargar un archivo tar).** Lo mismo, como archivo tar, con **Download Tar File** (descargar el tar).

Si no está seguro, descargue primero el zip. Es la opción segura.

Como propietario ve las tres opciones en sus propios equipos.

## Cuando algo va mal

- La lista de copias muestra errores: abra el enlace **XferLOG** (registro de transferencia) de la copia y envíeselo a su administrador.
- La última copia es antigua: probablemente el equipo estaba apagado a las horas de las copias. Lance una a mano.
- No ve ningún equipo, o ve muy pocos: pida al administrador que compruebe su nombre en la lista de hosts.
