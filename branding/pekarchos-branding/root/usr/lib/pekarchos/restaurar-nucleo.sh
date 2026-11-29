#!/usr/bin/env bash
# Copia el núcleo y el microcódigo a /boot del sistema instalado.
# archiso deja el vmlinuz en /usr/lib/modules (y en el medio en vivo),
# pero no en el squashfs de /boot. Lo llama Calamares sin chroot, con ${ROOT}.
set -euo pipefail

DEST="${1:-}"
if [[ -z "${DEST}" || "${DEST}" == / ]]; then
	echo "restaurar-nucleo.sh: hace falta la raíz del sistema instalado." >&2
	exit 1
fi

install -d "${DEST}/boot"

copiar_vmlinuz() {
	local d kver pkgbase
	if [[ -f "${DEST}/boot/vmlinuz-linux" ]]; then
		echo "Ya está ${DEST}/boot/vmlinuz-linux."
		return 0
	fi
	for d in "${DEST}/usr/lib/modules"/*; do
		[[ -f "${d}/vmlinuz" ]] || continue
		kver=$(basename "${d}")
		pkgbase=linux
		if [[ -f "${d}/pkgbase" ]]; then
			pkgbase=$(tr -d '[:space:]' < "${d}/pkgbase")
		fi
		if [[ "${pkgbase}" == linux ]]; then
			install -m644 "${d}/vmlinuz" "${DEST}/boot/vmlinuz-linux"
			echo "Núcleo ${kver} copiado a /boot/vmlinuz-linux."
			return 0
		fi
	done
	# Si no hay pkgbase linux, usa el primer vmlinuz que encuentre.
	for d in "${DEST}/usr/lib/modules"/*; do
		[[ -f "${d}/vmlinuz" ]] || continue
		install -m644 "${d}/vmlinuz" "${DEST}/boot/vmlinuz-linux"
		echo "Núcleo $(basename "${d}") copiado a /boot/vmlinuz-linux."
		return 0
	done
	local cand
	for cand in \
		/run/archiso/bootmnt/pekarchos/boot/x86_64/vmlinuz-linux \
		/boot/vmlinuz-linux; do
		if [[ -f "${cand}" ]]; then
			install -m644 "${cand}" "${DEST}/boot/vmlinuz-linux"
			echo "Núcleo copiado desde ${cand}."
			return 0
		fi
	done
	echo "No encuentro vmlinuz para copiar a ${DEST}/boot." >&2
	return 1
}

copiar_ucode() {
	local name cand
	for name in intel-ucode.img amd-ucode.img; do
		if [[ -f "${DEST}/boot/${name}" ]]; then
			continue
		fi
		for cand in \
			"/run/archiso/bootmnt/pekarchos/boot/x86_64/${name}" \
			"/boot/${name}"; do
			if [[ -f "${cand}" ]]; then
				install -m644 "${cand}" "${DEST}/boot/${name}"
				echo "Microcódigo ${name} copiado desde ${cand}."
				break
			fi
		done
	done
}

copiar_vmlinuz
copiar_ucode
