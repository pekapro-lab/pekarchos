#!/usr/bin/env bash
# Copia el os-release de PekarchOS sobre el de Arch (lo posee filesystem).
set -euo pipefail
src=/usr/share/pekarchos/os-release
if [[ ! -f "${src}" ]]; then
	echo "aplicar-os-release.sh: no está ${src}." >&2
	exit 1
fi
if ! grep -qE '^NAME="?PekarchOS"?' "${src}" || ! grep -qE '^ID="?pekarchos"?' "${src}" || ! grep -qE '^ID_LIKE="?arch"?' "${src}"; then
	echo "aplicar-os-release.sh: ${src} no es el de PekarchOS." >&2
	exit 1
fi
if grep -q '@PEKARCHOS_VERSION@' "${src}"; then
	echo "AVISO: ${src} todavía tiene el marcador de versión." >&2
fi
install -Dm644 "${src}" /usr/lib/os-release
ln -sfn ../usr/lib/os-release /etc/os-release
