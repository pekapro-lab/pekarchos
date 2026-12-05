#!/usr/bin/env bash
# Comprobaciones ligeras: versión única, menú de la ISO, marca y sintaxis.
# No construye la ISO.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}"

fallo() {
	echo "ERROR: $*" >&2
	exit 1
}

ver="$(tr -d '[:space:]' < VERSION)"
[[ "${ver}" == "0.3.1" ]] || fallo "VERSION es «${ver}» y esta fase es 0.3.1."

grep -q '@PEKARCHOS_VERSION@' branding/pekarchos-branding/root/usr/share/pekarchos/os-release \
	|| fallo "os-release no toma la versión de VERSION."
grep -q 'LOGO=pekarchos' branding/pekarchos-branding/root/usr/share/pekarchos/os-release
grep -q '@PEKARCHOS_VERSION@' branding/pekarchos-branding/root/etc/xdg/kcm-about-distrorc
grep -q 'LogoPath=/usr/share/pekarchos/logo-full.png' branding/pekarchos-branding/root/etc/xdg/kcm-about-distrorc

(
	# shellcheck disable=SC1091
	source branding/pekarchos-branding/PKGBUILD
	[[ "${pkgver}" == "${ver}" ]] || fallo "El PKGBUILD resolvió ${pkgver}."
)

PEKARCHOS_VERSION="${ver}" bash -c '
	declare -A file_permissions
	# shellcheck disable=SC1091
	source archiso/profiledef.sh
	[[ "${iso_version}" == "0.3.1" ]]
	[[ " ${bootmodes[*]} " == *" uefi.grub "* ]]
	[[ " ${bootmodes[*]} " == *" bios.syslinux "* ]]
	[[ "${kernel_params_x86_64}" != *ttyS0* ]]
' || fallo "profiledef.sh no lee la versión o el modo de arranque."

paquetes=archiso/packages.x86_64
for necesario in kinfocenter vulkan-tools wayland-utils clinfo aha plymouth \
	linux-firmware-nvidia linux-firmware-amd linux-firmware-amdgpu firefox \
	calamares-git ckbcomp grub efibootmgr os-prober; do
	grep -qx "${necesario}" "${paquetes}" || fallo "Falta ${necesario} en la ISO."
done
if grep -qx 'google-chrome' "${paquetes}"; then
	fallo "google-chrome no puede ir en la ISO."
fi
if grep -q 'try_aur google-chrome' scripts/build-iso.sh; then
	fallo "La construcción sigue empaquetando Chrome."
fi
if grep -R -I -n --exclude=check.sh -- '--ozone-platform=wayland' branding archiso scripts tools .github; then
	fallo "Hay un --ozone-platform=wayland fijo. En X11 Chrome no arranca."
fi

for menu in archiso/grub/grub.cfg archiso/grub/loopback.cfg archiso/syslinux/archiso_sys-linux.cfg; do
	grep -q 'nomodeset' "${menu}" || fallo "${menu} no tiene gráficos seguros."
	grep -q 'processor.max_cstate=5' "${menu}" || fallo "${menu} no tiene el límite de C-state."
	grep -q 'usbcore.autosuspend=-1' "${menu}" || fallo "${menu} no tiene el ajuste de USB."
	grep -q 'pcie_aspm=off' "${menu}" || fallo "${menu} no tiene pcie_aspm=off."
done
grep -q 'gráficos seguros' archiso/grub/grub.cfg
grep -q 'graficos seguros' archiso/syslinux/archiso_sys-linux.cfg

test -f branding/pekarchos-branding/root/usr/share/icons/hicolor/48x48/apps/pekarchos.png
test -f branding/pekarchos-branding/root/usr/share/icons/hicolor/scalable/apps/pekarchos.svg
test -f branding/pekarchos-branding/root/usr/share/pekarchos/logo-full.png
test -f branding/pekarchos-branding/root/usr/share/pekarchos/logo.png
test -f branding/pekarchos-branding/root/usr/share/plymouth/themes/pekarchos/pekarchos.script
test -f branding/pekarchos-branding/root/usr/share/grub/themes/pekarchos/theme.txt
test -f branding/pekarchos-branding/root/etc/skel/.face.icon
grep -q 'install -m 0755' branding/pekarchos-branding/root/usr/lib/pekarchos/colocar-lanzadores.sh
grep -q 'Icon=pekarchos' branding/pekarchos-branding/root/usr/share/applications/pekarchos-welcome.desktop
grep -q 'unpackfs' branding/pekarchos-branding/root/etc/calamares/settings.conf
grep -q 'netinstall@escritorios' branding/pekarchos-branding/root/etc/calamares/settings.conf
grep -q 'netinstall@gpu' branding/pekarchos-branding/root/etc/calamares/settings.conf
grep -q 'immutable: true' branding/pekarchos-branding/root/etc/calamares/modules/netinstall_gpu.conf
grep -q 'nvidia-open' branding/pekarchos-branding/root/etc/calamares/modules/netinstall_gpu.conf
if grep -R -n -E 'pacman .*390|nvidia-390xx-dkms' branding/pekarchos-branding/root/etc/calamares >/dev/null; then
	fallo "Calamares no puede instalar el controlador 390 en esta fase."
fi
if grep -n 'pacman ' branding/pekarchos-branding/root/usr/lib/pekarchos/gpu-390-hook.sh >/dev/null; then
	fallo "El gancho de NVIDIA 390 no puede llamar a pacman todavía."
fi
python3 - <<'PY'
import re
from pathlib import Path
root = Path("branding/pekarchos-branding/root/etc/calamares")
text = (root / "settings.conf").read_text()
names = re.findall(r"^\s+- ([a-z0-9]+(?:@[a-z0-9]+)?)\s*$", text, re.M)
missing = []
for name in names:
    base, _, inst = name.partition("@")
    conf = root / "modules" / (f"{base}_{inst}.conf" if inst else f"{base}.conf")
    if not conf.is_file():
        missing.append(str(conf))
if missing:
    raise SystemExit("Faltan configuraciones de Calamares: " + ", ".join(missing))

# Cada instancia (netinstall@…, shellprocess@…) tiene que declarar su .conf.
# Sin "config:" Calamares no carga el archivo y la lista de escritorios sale vacía.
inst_block = re.search(r"^instances:\n(.*?)\nsequence:", text, re.S | re.M)
if not inst_block:
    raise SystemExit("settings.conf no tiene el bloque instances.")
entries = re.split(r"\n\s*- id:", "\n" + inst_block.group(1))
for raw in entries:
    raw = raw.strip()
    if not raw:
        continue
    lines = raw.splitlines()
    inst_id = lines[0].strip()
    body = "\n".join(lines[1:])
    conf_m = re.search(r"^\s*config:\s*(\S+)\s*$", body, re.M)
    if not conf_m:
        raise SystemExit(f"La instancia {inst_id} no tiene config: en settings.conf.")
    conf_path = root / "modules" / conf_m.group(1)
    if not conf_path.is_file():
        raise SystemExit(f"No existe {conf_path} (instancia {inst_id}).")

for conf in (root / "modules").glob("shellprocess_*.conf"):
    data = conf.read_text()
    if "{{user}}" in data or re.search(r"^\s*args:\s*$", data, re.M):
        raise SystemExit(
            f"{conf} debe pasar el usuario como ${{USER}} en la orden, no con {{{{user}}}} ni args:."
        )
PY
python3 - <<'ENDUTF'
import re
from pathlib import Path
root = Path("branding/pekarchos-branding/root")
text_suffixes = {
    ".conf", ".desktop", ".qml", ".sh", ".md", ".yml", ".yaml",
    ".desc", ".txt", ".json", ".css", ".profile", ".colors",
    ".colorscheme", ".install", ".jsonc",
}
skip_parts = {"__pycache__"}
bad = []
for path in (root / "etc/calamares").rglob("*"):
    if not path.is_file() or path.suffix.lower() not in text_suffixes:
        continue
    if any(part in skip_parts for part in path.parts):
        continue
    data = path.read_bytes()
    try:
        data.decode("utf-8")
    except UnicodeDecodeError as exc:
        bad.append(f"{path}: {exc}")
if bad:
    raise SystemExit("Archivos de Calamares que no están en UTF-8:\n" + "\n".join(bad))

mount = (root / "etc/calamares/modules/mount.conf").read_text(encoding="utf-8")
if "extraMounts:" not in mount or "mountPoint: /proc" not in mount:
    raise SystemExit("mount.conf tiene que montar /proc en el destino (extraMounts).")

settings = (root / "etc/calamares/settings.conf").read_text(encoding="utf-8")
exec_block = settings.split("exec:", 1)[-1].split("show:", 1)[0]
if "shellprocess@nucleo" not in exec_block:
    raise SystemExit("Falta shellprocess@nucleo en la secuencia exec.")
if exec_block.find("shellprocess@nucleo") > exec_block.find("initcpio"):
    raise SystemExit("shellprocess@nucleo tiene que ir antes de initcpio.")

if "efivarfs" not in mount or "mountPoint: /sys/firmware/efi/efivars" not in mount:
    raise SystemExit("mount.conf tiene que montar efivarfs (NVRAM de UEFI).")

boot = (root / "etc/calamares/modules/bootloader.conf").read_text(encoding="utf-8")
if not re.search(r'^installEFIFallback:\s*true\s*$', boot, re.M):
    raise SystemExit("bootloader.conf tiene que tener installEFIFallback: true (EFI/BOOT/BOOTX64.EFI).")
if not re.search(r'^efiBootLoader:\s*grub\s*$', boot, re.M):
    raise SystemExit("bootloader.conf tiene que usar efiBootLoader: grub.")
if not re.search(r'^efiBootloaderId:\s*PekarchOS\s*$', boot, re.M):
    raise SystemExit("bootloader.conf tiene que tener efiBootloaderId: PekarchOS.")
if not re.search(r'^grubCfg:\s*/boot/grub/grub.cfg\s*$', boot, re.M):
    raise SystemExit("bootloader.conf tiene que apuntar grubCfg a /boot/grub/grub.cfg.")

part = (root / "etc/calamares/modules/partition.conf").read_text(encoding="utf-8")
if "mountPoint: /boot/efi" not in part:
    raise SystemExit("partition.conf tiene que montar la EFI en /boot/efi.")

if "shellprocess@arranque" not in exec_block:
    raise SystemExit("Falta shellprocess@arranque en la secuencia exec.")
# "bootloader" no forma parte de otro nombre de la lista exec.
if exec_block.find("shellprocess@arranque") < exec_block.find("bootloader"):
    raise SystemExit("shellprocess@arranque tiene que ir después de bootloader.")
if exec_block.find("umount") != -1 and exec_block.find("shellprocess@arranque") > exec_block.find("umount"):
    raise SystemExit("shellprocess@arranque tiene que ir antes de umount.")

if "removeuser" not in exec_block:
    raise SystemExit("Falta removeuser en la secuencia exec.")
if exec_block.find("removeuser") < exec_block.find("- users"):
    raise SystemExit("removeuser tiene que ir después de users.")

rmu = (root / "etc/calamares/modules/removeuser.conf").read_text(encoding="utf-8")
if not re.search(r'^username:\s*live\s*$', rmu, re.M):
    raise SystemExit("removeuser.conf tiene que quitar el usuario live.")

if "shellprocess@sinlive" not in exec_block:
    raise SystemExit("Falta shellprocess@sinlive en la secuencia exec.")
if exec_block.find("shellprocess@sinlive") < exec_block.find("displaymanager"):
    raise SystemExit("shellprocess@sinlive tiene que ir después de displaymanager.")
if exec_block.find("umount") != -1 and exec_block.find("shellprocess@sinlive") > exec_block.find("umount"):
    raise SystemExit("shellprocess@sinlive tiene que ir antes de umount.")

comun = (root / "usr/lib/pekarchos/comun.sh").read_text(encoding="utf-8")
if "calamares-git" not in comun or "10-autologin.conf" not in comun or "state.conf" not in comun:
    raise SystemExit("comun.sh tiene que quitar Calamares, 10-autologin.conf y el state de SDDM.")
if "aplicar_os_release" not in comun:
    raise SystemExit("comun.sh tiene que aplicar el os-release de PekarchOS.")

osrel = (root / "usr/share/pekarchos/os-release").read_text(encoding="utf-8")
if 'NAME="PekarchOS"' not in osrel or not re.search(r'^ID=pekarchos\s*$', osrel, re.M) or not re.search(r'^ID_LIKE=arch\s*$', osrel, re.M):
    raise SystemExit("os-release tiene que ser NAME=PekarchOS, ID=pekarchos, ID_LIKE=arch.")
app = (root / "usr/lib/pekarchos/aplicar-os-release.sh").read_text(encoding="utf-8")
if "NAME=PekarchOS" in app and "NAME=\"?PekarchOS" not in app and 'NAME="?PekarchOS' not in app:
    raise SystemExit("aplicar-os-release.sh tiene que aceptar NAME=\"PekarchOS\" (el archivo real lleva comillas).")

hook = root / "usr/share/libalpm/hooks/pekarchos-os-release.hook"
if not hook.is_file() or "aplicar-os-release.sh" not in hook.read_text(encoding="utf-8"):
    raise SystemExit("Falta el gancho de pacman que restaura os-release.")

qml = (root / "usr/share/sddm/themes/pekarchos/Main.qml").read_text(encoding="utf-8")
if '|| "live"' in qml or "|| 'live'" in qml:
    raise SystemExit("El tema de SDDM no puede rellenar el usuario live en el sistema instalado.")

welcome = (root / "usr/local/bin/pekarchos-welcome").read_text(encoding="utf-8")
if "def is_live_session()" not in welcome or "is_live_session()" not in welcome.split("Instalar con Calamares", 1)[-1]:
    raise SystemExit("La bienvenida solo puede mostrar «Instalar con Calamares» en la sesión live.")

wconf = (root / "etc/calamares/modules/welcome.conf").read_text(encoding="utf-8")
check_m = re.search(r"check:\n((?:    - .*\n)+)", wconf)
if not check_m or "internet" not in check_m.group(1):
    raise SystemExit("welcome.conf tiene que comprobar internet (hasInternet para packages).")
pkg = (root / "etc/calamares/modules/packages.conf").read_text(encoding="utf-8")
pkg_active = "\n".join(l for l in pkg.splitlines() if not l.strip().startswith("#"))
if re.search(r"^skip_if_no_internet:\s*true\s*$", pkg_active, re.M):
    raise SystemExit("packages.conf no puede omitir la instalación si no hay hasInternet.")
if "backend: pacman" not in pkg_active:
    raise SystemExit("packages.conf tiene que usar backend: pacman.")
if "packages" not in exec_block:
    raise SystemExit("Falta packages en la secuencia exec.")
if "netinstall@escritorios" not in settings or "netinstall@gpu" not in settings:
    raise SystemExit("Faltan las instancias netinstall en settings.conf.")
if "preparar_pacman_destino" not in (root / "usr/lib/pekarchos/comun.sh").read_text(encoding="utf-8"):
    raise SystemExit("Falta preparar_pacman_destino (llavero y repo [pekarchos]).")
if "preservefiles" not in exec_block:
    raise SystemExit("Falta preservefiles en la secuencia exec.")
if exec_block.find("umount") != -1 and exec_block.find("preservefiles") > exec_block.find("umount"):
    raise SystemExit("preservefiles tiene que ir antes de umount.")
pf = (root / "etc/calamares/modules/preservefiles.conf").read_text(encoding="utf-8")
if "from: log" not in pf or "/var/log/installation.log" not in pf:
    raise SystemExit("preservefiles.conf tiene que copiar el registro a /var/log/installation.log.")

ksplashrc_path = root / "etc/xdg/ksplashrc"
if not ksplashrc_path.is_file():
    raise SystemExit("Falta /etc/xdg/ksplashrc con el tema de bienvenida de PekarchOS.")
ksplashrc = ksplashrc_path.read_text(encoding="utf-8")
if not re.search(r"^Theme=org\.pekarchos\.desktop\s*$", ksplashrc, re.M):
    raise SystemExit("ksplashrc tiene que usar Theme=org.pekarchos.desktop.")
laf = root / "usr/share/plasma/look-and-feel/org.pekarchos.desktop"
meta = laf / "metadata.json"
splash_qml = laf / "contents/splash/Splash.qml"
if not meta.is_file() or not splash_qml.is_file():
    raise SystemExit("Falta el paquete look-and-feel de la pantalla de bienvenida PekarchOS.")
meta_txt = meta.read_text(encoding="utf-8")
if '"Id": "org.pekarchos.desktop"' not in meta_txt or "Plasma/LookAndFeel" not in meta_txt:
    raise SystemExit("metadata.json del ksplash no declara Id org.pekarchos.desktop.")
qml_splash = splash_qml.read_text(encoding="utf-8")
if "/usr/share/pekarchos/logo-full.png" not in qml_splash or "/usr/share/pekarchos/wallpaper.png" not in qml_splash:
    raise SystemExit("Splash.qml tiene que usar el logo y el fondo de PekarchOS.")
ENDUTF
grep -q 'aur_build_required calamares-git' scripts/build-iso.sh
grep -q 'd62849a39a97dbcd4bd9389ebc38e9643a81fa86' scripts/build-iso.sh
test -f branding/pins/calamares-git.commit
test -f branding/pins/ckbcomp.commit
test -f branding/pins/shelly-bin.commit
grep -q 'try_aur shelly-bin' scripts/build-iso.sh
if grep -q 'foobillard++' archiso/packages.x86_64 scripts/build-iso.sh branding/pekarchos-branding/root/usr/share/pekarchos/postinstall.sh branding/pekarchos-branding/root/usr/local/bin/pekarchos-welcome; then
	fallo "foobillard++ no debe quedar en la ISO ni en la bienvenida."
fi
if [[ -e branding/pins/foobillard++.commit ]]; then
	fallo "El pin de foobillard++ ya no se usa."
fi
test -f branding/pekarchos-branding/root/usr/share/applications/pekabillar3d.desktop
test -f branding/pekarchos-branding/root/usr/share/applications/puter-office.desktop
grep -q 'xdg-open https://office.puter.com/es/' branding/pekarchos-branding/root/usr/share/applications/puter-office.desktop
if grep -q 'puter-office.desktop' branding/pekarchos-branding/root/usr/local/bin/pekarchos-install branding/pekarchos-branding/root/usr/lib/pekarchos/calamares-sin-live.sh; then
	fallo "el instalador no debe borrar el atajo de Puter Office."
fi
if command -v desktop-file-validate >/dev/null; then
	desktop-file-validate branding/pekarchos-branding/root/usr/share/applications/puter-office.desktop
fi
test -x branding/pekarchos-branding/root/usr/local/bin/pekabillar3d
test -f branding/pekarchos-branding/root/usr/share/icons/hicolor/scalable/apps/pekabillar3d.svg
grep -q 'https://pekapro-lab.github.io/Pekabillar3D/' branding/pekarchos-branding/root/usr/local/bin/pekabillar3d
grep -q 'pekabillar3d.desktop' branding/pekarchos-branding/root/usr/lib/pekarchos/colocar-lanzadores.sh
grep -qx 'shelly-bin' archiso/packages.x86_64
grep -q '^User=live$' archiso/airootfs/etc/sddm.conf.d/10-autologin.conf
grep -q '^Session=plasma$' archiso/airootfs/etc/sddm.conf.d/10-autologin.conf
grep -q 'CC BY-SA 4.0' LICENSE-ARTWORK
grep -q 'CC BY-SA 4.0' THIRD-PARTY.md
python3 -c 'import json; json.load(open("branding/pekarchos-branding/root/usr/share/pekarchos/archinstall.json"))'

if grep -q 'upload-artifact' .github/workflows/build-iso.yml; then
	fallo "El flujo todavía sube la ISO como artefacto."
fi
if grep -q 'branches:' .github/workflows/build-iso.yml; then
	fallo "El flujo no debe construir en cada push a una rama."
fi

tmp=$(mktemp -d)
printf 'x\n' >"${tmp}/pekarchos-0.3.0-x86_64.iso"
(
	cd "${tmp}"
	sha256sum ./*.iso | sed 's| \./| |' > SHA256SUMS
)
grep -q 'pekarchos-0.3.0-x86_64.iso$' "${tmp}/SHA256SUMS"
if grep -q '/' "${tmp}/SHA256SUMS"; then
	fallo "La suma de prueba de ejemplo lleva una ruta."
fi
rm -rf "${tmp}"

scripts=(
	scripts/build-iso.sh
	scripts/check.sh
	scripts/test-install-qemu.sh
	scripts/test-netinstall-packages.sh
	archiso/profiledef.sh
	archiso/airootfs/root/customize_airootfs.sh
	archiso/airootfs/usr/local/bin/pekarchos-export-branding
	branding/pekarchos-branding/root/usr/lib/pekarchos/install-chroot.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/comun.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/colocar-lanzadores.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/poner-avatar.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/calamares-limpiar.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/gpu-390-hook.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/instalar-firmware.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/post-install.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/restaurar-nucleo.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/asegurar-arranque-efi.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/aplicar-os-release.sh
	branding/pekarchos-branding/root/usr/lib/pekarchos/calamares-sin-live.sh
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-calamares
	branding/pekarchos-branding/root/usr/local/bin/pekabillar3d
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-install
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-install-archinstall
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-welcome-install
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-gpu-quirks
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-trust-launchers
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-apply-look
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-sddm-xsetup
	branding/pekarchos-branding/root/usr/share/pekarchos/postinstall.sh
)
for script in "${scripts[@]}"; do
	bash -n "${script}"
done

if command -v shellcheck >/dev/null 2>&1; then
	# info: avisos previos (comillas a propósito, printf -v). warning y error sí paran.
	shellcheck -S warning -x "${scripts[@]}"
else
	echo "shellcheck no está instalado; solo se hizo bash -n."
fi

python3 -m py_compile \
	tools/generate_assets.py \
	tools/make_logo_icons.py \
	branding/pekarchos-branding/root/usr/local/bin/pekarchos-welcome \
	scripts/test_netinstall_packages.py

echo "Comprobaciones ligeras correctas (versión ${ver})."
