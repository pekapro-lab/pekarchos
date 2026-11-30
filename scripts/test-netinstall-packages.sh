#!/usr/bin/env bash
# Comprueba que Calamares instalaría los escritorios de netinstall, y
# que los paquetes del grupo i3 existen y dejan la sesión i3.
# 1) Cableado YAML y reproducción del salto silencioso de packages/main.py.
# 2) En Docker (imagen archlinux) instala ese grupo y exige i3.desktop.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}"

fallo() { echo "ERROR: $*" >&2; exit 1; }

python3 "${ROOT}/scripts/test_netinstall_packages.py"

pkgfile=/tmp/pekarchos-netinstall-i3-packages.txt
[[ -s "${pkgfile}" ]] || fallo "no hay lista de paquetes i3."
mapfile -t pkg_arr < "${pkgfile}"
pkgs="${pkg_arr[*]}"
[[ -n "${pkgs// }" ]] || fallo "la lista de paquetes i3 está vacía."

docker_bin=""
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
	docker_bin="docker"
elif command -v docker >/dev/null 2>&1 && sudo -n docker info >/dev/null 2>&1; then
	docker_bin="sudo -n docker"
fi

if [[ -z "${docker_bin}" ]]; then
	if [[ "${PEKARCHOS_NETINSTALL_REQUIRE_PACMAN:-}" == 1 ]]; then
		fallo "hace falta Docker con Arch para instalar el grupo i3."
	fi
	echo "AVISO: no hay Docker; solo se hicieron las comprobaciones estáticas."
	exit 0
fi

echo "==> Instalando en Arch (Docker) el grupo i3 de netinstall: ${pkgs}"
# shellcheck disable=SC2086
${docker_bin} run --rm --name pekarchos-netinstall-i3 archlinux:latest bash -c "
set -euo pipefail
pacman-key --init
pacman-key --populate archlinux
pacman -Sy --noconfirm
# Evita el menú de proveedores de ttf-font en CI.
pacman -S --noconfirm --needed ttf-dejavu
pacman -S --noconfirm --needed ${pkgs}
if [[ ! -f /usr/share/xsessions/i3.desktop ]]; then
	echo 'Falta /usr/share/xsessions/i3.desktop después de instalar: ${pkgs}' >&2
	find /usr/share/xsessions /usr/share/wayland-sessions -type f -print 2>/dev/null || true
	exit 1
fi
echo 'OK: /usr/share/xsessions/i3.desktop existe tras instalar el grupo i3 de netinstall.'
pacman -Q i3-wm
"

echo "Prueba de netinstall/packages correcta (estática + pacman i3 en Arch)."
