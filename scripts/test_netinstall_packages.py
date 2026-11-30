#!/usr/bin/env python3
"""Comprueba el cableado netinstall -> packages y el salto silencioso de Calamares."""
from __future__ import annotations

import re
from pathlib import Path

try:
    import yaml
except ImportError:
    yaml = None

ROOT = Path(__file__).resolve().parents[1]
CAL = ROOT / "branding/pekarchos-branding/root/etc/calamares"


def fail(msg: str) -> None:
    raise SystemExit(f"ERROR: {msg}")


def would_skip(skip_if_no_internet, has_internet) -> bool:
    # Igual que packages/main.py de Calamares d62849a:
    # if skip_this and not hasInternet: return None  (sin error)
    return bool(skip_if_no_internet) and not has_internet


def exec_and_first_show(settings: str) -> tuple[str, str]:
    tokens = re.findall(r"^  - (show|exec):\n((?:      .*\n)*)", settings, re.M)
    if len(tokens) >= 2:
        show_ui = tokens[0][1]
        exec_block = next(body for name, body in tokens if name == "exec")
        return show_ui, exec_block
    exec_block = settings.split("exec:", 1)[-1].split("show:", 1)[0]
    show_ui = settings.split("sequence:", 1)[-1].split("exec:", 1)[0]
    return show_ui, exec_block


def active_yaml_text(path: Path) -> str:
    return "\n".join(
        l for l in path.read_text(encoding="utf-8").splitlines() if not l.strip().startswith("#")
    )


def i3_packages(text: str) -> list[str]:
    if yaml:
        data = yaml.safe_load(text) or {}
        groups = data.get("groups") or []
        i3 = next(
            (g for g in groups if isinstance(g, dict) and "i3" in str(g.get("name", "")).lower()),
            None,
        )
        if not i3:
            fail("netinstall_escritorios.conf no tiene el grupo i3.")
        return list(i3.get("packages") or [])
    m = re.search(r'name: "i3[\s\S]*?packages:\n((?:      - .*\n)+)', text)
    if not m:
        fail("no pude leer los paquetes de i3.")
    return re.findall(r"- (\S+)", m.group(1))


def main() -> int:
    settings = (CAL / "settings.conf").read_text(encoding="utf-8")
    show_ui, exec_block = exec_and_first_show(settings)
    if "netinstall@escritorios" not in show_ui or "netinstall@gpu" not in show_ui:
        fail("Faltan netinstall@escritorios o netinstall@gpu en la fase show.")
    if "packages" not in exec_block:
        fail("Falta el módulo packages en la secuencia exec.")
    if exec_block.find("packages") < exec_block.find("unpackfs"):
        fail("packages tiene que ir después de unpackfs.")

    for inst, conf in (("escritorios", "netinstall_escritorios.conf"), ("gpu", "netinstall_gpu.conf")):
        if f"id: {inst}" not in settings or f"config: {conf}" not in settings:
            fail(f"La instancia {inst} no declara config: {conf}.")
        if not (CAL / "modules" / conf).is_file():
            fail(f"No existe {conf}.")

    pkg_active = active_yaml_text(CAL / "modules/packages.conf")
    if not re.search(r"^backend:\s*pacman\s*$", pkg_active, re.M):
        fail("packages.conf tiene que usar backend: pacman.")
    if not re.search(r"^update_db:\s*true\s*$", pkg_active, re.M):
        fail("packages.conf tiene que tener update_db: true.")
    if re.search(r"^skip_if_no_internet:\s*true\s*$", pkg_active, re.M):
        fail(
            "packages.conf no puede tener skip_if_no_internet: true: "
            "si hasInternet no está, Calamares omite los escritorios sin error."
        )
    if not re.search(r"^skip_if_no_internet:\s*false\s*$", pkg_active, re.M):
        fail("packages.conf tiene que tener skip_if_no_internet: false.")

    welcome = (CAL / "modules/welcome.conf").read_text(encoding="utf-8")
    check_m = re.search(r"check:\n((?:    - .*\n)+)", welcome)
    if not check_m or "internet" not in check_m.group(1):
        fail("welcome.conf tiene que comprobar internet (así se rellena hasInternet).")
    req_m = re.search(r"required:\n((?:    - .*\n)+)", welcome)
    if req_m and re.search(r"^- internet\s*$", req_m.group(1), re.M):
        fail("internet no debe ser obligatorio en welcome: la instalación por defecto tiene que poder hacerse sin red.")
    if "internetCheckUrl:" not in welcome:
        fail("welcome.conf necesita internetCheckUrl.")

    if not would_skip(True, None):
        fail("El detector de la regresión no reproduce el salto de packages.")
    print("Reproducido: skip_if_no_internet: true y hasInternet ausente omiten packages sin error.")
    if would_skip(False, None) or would_skip(False, False):
        fail("Con skip_if_no_internet: false packages no debería omitirse en silencio.")
    print("Con skip_if_no_internet: false el módulo packages no se omite en silencio.")

    packages = i3_packages((CAL / "modules/netinstall_escritorios.conf").read_text(encoding="utf-8"))
    if "i3-wm" not in packages:
        fail(f"El grupo i3 no incluye i3-wm: {packages}")
    Path("/tmp/pekarchos-netinstall-i3-packages.txt").write_text("\n".join(packages) + "\n", encoding="utf-8")
    print("Paquetes del grupo i3:", " ".join(packages))

    comun = (ROOT / "branding/pekarchos-branding/root/usr/lib/pekarchos/comun.sh").read_text(encoding="utf-8")
    if "preparar_pacman_destino" not in comun:
        fail("comun.sh tiene que preparar pacman y quitar [pekarchos] en el destino.")
    limpiar = (ROOT / "branding/pekarchos-branding/root/usr/lib/pekarchos/calamares-limpiar.sh").read_text(encoding="utf-8")
    if "preparar_pacman_destino" not in limpiar:
        fail("calamares-limpiar.sh tiene que llamar a preparar_pacman_destino.")
    print("Comprobaciones estáticas de netinstall/packages correctas.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
