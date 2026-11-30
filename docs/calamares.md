# Etapas de Calamares en PekarchOS

## Flujo completo (`settings.conf`)

### 1. Fase de interfaz (show)

Orden en el que el usuario ve las pantallas:

1. **welcome** — Pantalla de bienvenida
2. **locale** — Idioma y zona horaria
3. **keyboard** — Distribución de teclado
4. **partition** — Particionado del disco
5. **netinstall@escritorios** — Selección de escritorios extra
6. **netinstall@gpu** — Selección de drivers gráficos
7. **users** — Creación del usuario y contraseña
8. **summary** — Resumen antes de instalar

### 2. Fase de ejecución (exec)

Orden real de los pasos de instalación (dentro del chroot cuando corresponde):

| Orden | Módulo                  | Descripción |
|-------|-------------------------|-------------|
| 1     | partition               | Aplica el particionado elegido |
| 2     | mount                   | Monta las particiones, /proc, /sys y /dev |
| 3     | unpackfs                | Copia el sistema base desde el live |
| 4     | machineid               | Genera `/etc/machine-id` |
| 5     | fstab                   | Genera `/etc/fstab` |
| 6     | locale                  | Configura idioma |
| 7     | keyboard                | Configura teclado |
| 8     | localecfg               | Aplica configuración de locale |
| 9     | **shellprocess@limpiar**| Ejecuta `calamares-limpiar.sh` |
| 10    | **shellprocess@nucleo** | Copia vmlinuz y el microcódigo a `/boot` (sin chroot) |
| 11    | initcpiocfg             | Configura mkinitcpio |
| 12    | initcpio                | Genera la imagen initramfs |
| 13    | users                   | Crea el usuario y grupos |
| 14    | removeuser              | Quita la cuenta `live` del destino |
| 15    | **shellprocess@cuenta** | Ejecuta `poner-avatar.sh` + `colocar-lanzadores.sh` |
| 16    | displaymanager          | Configura SDDM |
| 17    | **shellprocess@sinlive** | Vuelve a quitar restos del live, escribe os-release y retira Calamares |
| 18    | networkcfg              | Configura red |
| 19    | hwclock                 | Configura reloj de hardware |
| 20    | services-systemd        | Activa servicios |
| 21    | packages                | Instala los escritorios y el controlador elegidos en netinstall (no se omite aunque falte hasInternet) |
| 22    | grubcfg                 | Genera configuración de GRUB |
| 23    | bootloader              | Instala el cargador de arranque (GRUB, con copia EFI de reserva) |
| 24    | **shellprocess@arranque** | En UEFI: NVRAM + `EFI/BOOT/BOOTX64.EFI` (`grub-install --removable`) |
| 25    | **shellprocess@cierre** | Ejecuta scripts de cierre |
| 26    | preservefiles           | Copia el registro de Calamares a `/var/log/installation.log` |
| 27    | umount                  | Desmonta las particiones |

### 3. Fase final (show)

- **finished** — Pantalla de instalación completada

## Scripts personalizados por etapa

### shellprocess@limpiar
Ejecuta `calamares-limpiar.sh`:
- Quita la cuenta `live`, el autologin y el estado de SDDM
- Limpia archivos que solo sirven en el live (`archiso.conf`, unidades, lanzadores)
- Elimina paquetes exclusivos del live, incluido `calamares-git`
- Escribe `/etc/os-release` de PekarchOS (antes de generar GRUB)
- Engancha Plymouth
- Inicializa las claves de pacman

### shellprocess@nucleo
Ejecuta `restaurar-nucleo.sh` en el sistema en vivo (`dontChroot: true`), no dentro del chroot:
- Copia `vmlinuz` desde `/usr/lib/modules` (o desde el medio en vivo) a `/boot/vmlinuz-linux`
- Copia el microcódigo Intel/AMD si falta
- archiso no deja el núcleo en el squashfs de `/boot`; el instalador de terminal ya hacía esta copia

### removeuser
Quita el usuario `live` del sistema copiado. El módulo no falla si ya lo quitó `shellprocess@limpiar`.

### shellprocess@cuenta
Ejecuta:
- `poner-avatar.sh` — Avatar por defecto del usuario
- `colocar-lanzadores.sh` — Crea carpetas XDG en español y copia lanzadores al escritorio

### shellprocess@sinlive
Ejecuta `calamares-sin-live.sh` después de `displaymanager`, para que no queden restos del live en el destino:
- Vuelve a quitar la cuenta `live`, el autologin, el sudoers y el estado de SDDM (`state.conf`)
- Escribe `/etc/os-release` de PekarchOS (`NAME=PekarchOS`, `ID=pekarchos`, `ID_LIKE=arch`)
- Quita `calamares-git` y el lanzador «Instalar PekarchOS (gráfico)»
- Si algo de eso sigue, la instalación falla

### shellprocess@arranque
Ejecuta `asegurar-arranque-efi.sh` dentro del chroot, después de `bootloader` y antes de desmontar:
- En BIOS no hace nada
- En UEFI instala GRUB en la NVRAM (`--bootloader-id=PekarchOS`) y la copia de reserva `EFI/BOOT/BOOTX64.EFI` (`grub-install --removable`), igual que el instalador de terminal
- `installEFIFallback` de Calamares solo copia el `.efi`; este paso escribe también el `grub.cfg` auxiliar que necesita el firmware
- Comprueba que existen `vmlinuz-linux`, `initramfs-linux.img`, `BOOTX64.EFI` y un menú de GRUB con núcleo
- En placas MSI (y en otras) el firmware a menudo no muestra la entrada de la NVRAM y solo arranca la copia de reserva

### shellprocess@cierre
Ejecuta:
- `gpu-390-hook.sh` — Gancho para NVIDIA 390 (actualmente desactivado)
- `instalar-firmware.sh` — Instala firmware necesario
- `post-install.sh` — Activa servicios, el cortafuegos y refuerza locale/teclado

## Notas

- Los módulos `netinstall` permiten seleccionar escritorios extra y drivers gráficos durante la instalación. Welcome comprueba internet (sin exigirlo) para rellenar `hasInternet`. `packages` tiene `skip_if_no_internet: false`, porque si no y `hasInternet` no está, Calamares omite los paquetes elegidos y la instalación termina bien.
- Antes de `packages`, `preparar_pacman_destino` inicia el llavero y quita el repositorio `[pekarchos]` de la ISO.
- `preservefiles` copia el registro de la sesión a `/var/log/installation.log` en el destino, antes de `umount`.
- La mayoría de los scripts viven en `/usr/lib/pekarchos/`.
