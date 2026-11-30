#!/usr/bin/env bash
# Lo llama Calamares dentro del sistema ya copiado (chroot).
set -euo pipefail
# shellcheck source=comun.sh
source /usr/lib/pekarchos/comun.sh
quitar_cuenta_live
limpiar_archivos_live
quitar_paquetes_live
aplicar_os_release
enganchar_plymouth
preparar_pacman_destino
