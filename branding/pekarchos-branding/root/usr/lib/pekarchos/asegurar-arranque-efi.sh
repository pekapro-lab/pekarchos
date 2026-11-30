#!/usr/bin/env bash
# Deja GRUB usable en UEFI: entrada en la NVRAM y copia de reserva
# EFI/BOOT/BOOTX64.EFI. El módulo bootloader de Calamares, aunque tenga
# installEFIFallback, solo copia el .efi y no deja el grub.cfg auxiliar;
# el instalador de terminal usa grub-install --removable.
set -euo pipefail

if [[ ! -d /sys/firmware/efi ]]; then
	echo "No es un arranque UEFI; no hace falta la copia de reserva EFI."
	exit 0
fi

EFI_DIR=""
for d in /boot/efi /efi /boot; do
	if mountpoint -q "${d}" && [[ "$(findmnt -no FSTYPE "${d}" || true)" == vfat ]]; then
		EFI_DIR="${d}"
		break
	fi
done

if [[ -z "${EFI_DIR}" ]]; then
	echo "No hay una partición EFI montada (FAT) en /boot/efi, /efi ni /boot." >&2
	exit 1
fi

echo "Partición EFI montada en ${EFI_DIR} ($(findmnt -no SOURCE,FSTYPE "${EFI_DIR}" || true))."

if [[ ! -f /boot/vmlinuz-linux ]]; then
	echo "Falta /boot/vmlinuz-linux. GRUB no tendría núcleo que cargar." >&2
	exit 1
fi
if [[ ! -f /boot/initramfs-linux.img ]]; then
	echo "Falta /boot/initramfs-linux.img." >&2
	exit 1
fi

nvram_ok=0
echo "Orden: grub-install --target=x86_64-efi --efi-directory=${EFI_DIR} --bootloader-id=PekarchOS"
if grub-install --target=x86_64-efi --efi-directory="${EFI_DIR}" --bootloader-id=PekarchOS; then
	nvram_ok=1
	echo "GRUB quedó registrado en la NVRAM con el identificador PekarchOS."
else
	echo "AVISO: grub-install no pudo registrar PekarchOS en la NVRAM."
fi

echo "Orden: grub-install --target=x86_64-efi --efi-directory=${EFI_DIR} --bootloader-id=PekarchOS --removable --no-nvram"
if grub-install --target=x86_64-efi --efi-directory="${EFI_DIR}" --bootloader-id=PekarchOS --removable --no-nvram; then
	echo "Copia de reserva escrita en EFI/BOOT/BOOTX64.EFI."
else
	echo "No se pudo escribir EFI/BOOT/BOOTX64.EFI." >&2
	if [[ "${nvram_ok}" != 1 ]]; then
		echo "Tampoco hay entrada en la NVRAM. El disco no arrancará." >&2
	fi
	exit 1
fi

mapa=$(find "${EFI_DIR}" \( -iname 'grubx64.efi' -o -iname 'bootx64.efi' \) -print || true)
if [[ -z "${mapa}" ]]; then
	echo "Contenido de ${EFI_DIR}:"
	find "${EFI_DIR}" -maxdepth 4 -type f -print || true
	echo "La partición EFI no contiene grubx64.efi ni BOOTX64.EFI." >&2
	exit 1
fi
if [[ ! -e "${EFI_DIR}/EFI/BOOT/BOOTX64.EFI" && ! -e "${EFI_DIR}/EFI/BOOT/bootx64.efi" ]]; then
	echo "Falta EFI/BOOT/BOOTX64.EFI tras grub-install --removable." >&2
	printf '%s\n' "${mapa}"
	exit 1
fi
echo "Binarios EFI:"
printf '%s\n' "${mapa}"

echo "Orden: grub-mkconfig -o /boot/grub/grub.cfg"
if ! grub-mkconfig -o /boot/grub/grub.cfg; then
	echo "grub-mkconfig no ha podido escribir /boot/grub/grub.cfg." >&2
	exit 1
fi
if ! grep -q 'menuentry' /boot/grub/grub.cfg || ! grep -q 'vmlinuz' /boot/grub/grub.cfg; then
	echo "El menú de GRUB está vacío o no apunta al núcleo." >&2
	exit 1
fi
