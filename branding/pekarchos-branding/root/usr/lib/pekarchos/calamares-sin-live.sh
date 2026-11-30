#!/usr/bin/env bash
# Segunda pasada, después de users y displaymanager: la cuenta live,
# el autologin, el os-release y Calamares no pueden quedarse en el destino.
set -euo pipefail
# shellcheck source=comun.sh
source /usr/lib/pekarchos/comun.sh
quitar_cuenta_live
quitar_paquetes_live
aplicar_os_release
if id live >/dev/null 2>&1; then
	fallo "el usuario live sigue en el sistema instalado."
fi
if grep -Rqs 'User=live' /etc/sddm.conf /etc/sddm.conf.d 2>/dev/null; then
	fallo "sigue un autologin del usuario live."
fi
if [[ -e /etc/sudoers.d/live ]]; then
	fallo "sigue /etc/sudoers.d/live."
fi
if [[ -e /etc/mkinitcpio.conf.d/archiso.conf ]]; then
	fallo "sigue /etc/mkinitcpio.conf.d/archiso.conf."
fi
if ! grep -q '^ID=pekarchos' /etc/os-release || ! grep -q '^NAME=PekarchOS' /etc/os-release; then
	fallo "/etc/os-release no es el de PekarchOS."
fi
if pacman -Q calamares-git >/dev/null 2>&1 || pacman -Q calamares >/dev/null 2>&1; then
	fallo "Calamares sigue instalado en el destino."
fi
if [[ -e /usr/share/applications/pekarchos-calamares.desktop || -e /usr/local/bin/pekarchos-calamares ]]; then
	fallo "sigue el lanzador de Calamares en el destino."
fi
