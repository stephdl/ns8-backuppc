# ns8-backuppc

[English](README.md) · [Français](README.fr.md) · **Español** · [Italiano](README.it.md) · [Deutsch](README.de.md)

Un servidor [BackupPC](https://backuppc.github.io/backuppc/) para [NethServer 8](https://github.com/NethServer/ns8-core).
BackupPC hace copias de seguridad de sus equipos Linux, Windows y macOS a través de la red, con rsync sobre SSH, SMB o rsyncd.
Guarda cada archivo una sola vez, lo comprime y ofrece una interfaz web para explorar y restaurar.
El módulo ejecuta BackupPC 4.4.0 en un contenedor, detrás de Traefik. Los usuarios inician sesión con un dominio de usuarios LDAP, o con un único usuario básico.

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

BackupPC recoge los datos. Los equipos no envían nada. Solo tienen que aceptar al servidor.
Cada equipo tiene un propietario. El propietario inicia sesión y ve solo sus propios equipos.

## Documentación

- [Guía de administración](docs/es/admin-guide.md): instalación, configuración, inicios de sesión y administradores, alertas, copia de seguridad del clúster, actualización, solución de problemas y cómo añadir equipos Linux y Windows.
- [Guía de usuario](docs/es/user-guide.md): para el propietario de un equipo. Iniciar sesión, lanzar una copia de seguridad, explorar, restaurar.
- [Arquitectura](docs/es/architecture.md): contenedor, volúmenes, variables, unidades systemd, acciones y detección.

## Inicio rápido

```sh
add-module ghcr.io/stephdl/backuppc:latest 1
```

La salida devuelve el nombre de la instancia, por ejemplo `backuppc1`. Después rellene la página Configuraciones, o ejecute:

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

Let's Encrypt necesita un nombre de dominio público para `host`, que apunte al nodo. Ponga `lets_encrypt` a `true` solo en ese caso.
HTTP siempre se redirige a HTTPS.

Abra `https://backuppc.example.org` e inicie sesión. Después añada su primer equipo. Vea [Añadir un equipo Linux](docs/es/admin-guide.md#añadir-un-equipo-linux-rsync-sobre-ssh).

![La página Configuraciones del módulo](docs/images/settings.png)

## Limitaciones conocidas

- El volumen `data`, que contiene las propias copias de seguridad, no está en la copia de seguridad del clúster. Una restauración recupera la configuración y la lista de hosts, no el historial de copias.
- El primer arranque de una versión nueva de BackupPC reescribe `config.pl`, y no hay vuelta atrás. Haga una copia de seguridad del módulo antes de una actualización.
- El módulo escribe la lista de administradores en cada arranque. No edite `$Conf{CgiAdminUsers}` en la interfaz de BackupPC.
- Las páginas de la interfaz web de BackupPC vienen de BackupPC. El módulo no las traduce.
- Los procedimientos para Windows de la guía de administración se ejecutaron en Windows 11 con BackupPC 4.4.0 y cygwin-rsyncd 3.2.3.1. Otras versiones de Windows pueden ser diferentes.

## Pruebas

Las pruebas de Robot Framework de [tests/](tests/) se ejecutan en un nodo NS8 recién instalado. El ejecutor está en `ns8-github-actions`, compartido por todos los módulos. Instálelo una vez:

    curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
    install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin

Después, desde este directorio:

    run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/backuppc:latest

Añada `RUN_UI_TESTS=true` para ejecutar también los casos con la etiqueta `ui`. Capturan las páginas del módulo en cluster-admin en `tests/outputs/browser/screenshot/`.

`build-images.sh` también ejecuta una prueba rápida con podman antes de construir la imagen del módulo. Arranca el contenedor y comprueba el inicio de sesión, la lista de administradores, la configuración del correo, un reinicio después de matar el contenedor, y una copia de seguridad y restauración locales con una suma de verificación. Una comprobación fallida detiene la construcción.

## Traducciones

La interfaz está traducida al inglés, francés, italiano, alemán, español, portugués, portugués
de Brasil, euskera y árabe, en `ui/public/i18n/<lang>/translation.json`. Este README y las
páginas de `docs/` están traducidos al francés, español, italiano y alemán, en `README.<lang>.md`
y `docs/<lang>/`.
