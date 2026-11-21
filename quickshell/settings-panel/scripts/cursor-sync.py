#!/usr/bin/env python3
"""Copia el tema y el tamaño del cursor de niri a todos los sitios que lo fijan.

FUENTE ÚNICA: `conf.d/cursor.kdl` (el bloque `cursor`). Lo que el panel escribe
ahí es lo que manda; este script no decide nada, solo propaga:

  · GTK 3 y GTK 4          → settings.ini (gtk-cursor-theme-name / -size)
  · gsettings (GNOME/dconf) → org.gnome.desktop.interface cursor-theme / cursor-size
  · ~/.icons/default       → Inherits= (el cursor por defecto de X, para Xwayland)

Solo escribe lo que cambia, de forma atómica, y conserva el resto de cada
archivo. Si el tema del cursor está vacío en niri, no toca el tema (Vacío = el
que ponga el escritorio), pero sí el tamaño.

USO:
    cursor-sync.py                 sincroniza con el HOME real
    cursor-sync.py --home DIR      sincroniza un árbol de prueba (no toca gsettings)
    cursor-sync.py --dry           muestra qué cambiaría y no escribe nada
"""

import os
import re
import subprocess
import sys


def parse_cursor(text):
    """Saca (tema, tamaño) del bloque `cursor` de niri. Los comentarios no
    cuentan: una línea `// xcursor-theme "X"` no es un ajuste."""
    body = []
    for line in text.split("\n"):
        code = line.split("//", 1)[0]
        body.append(code)
    code = "\n".join(body)
    m = re.search(r"\bcursor\s*\{(.*?)\}", code, re.S)
    if m is None:
        return None, None
    block = m.group(1)
    t = re.search(r'xcursor-theme\s+"([^"]*)"', block)
    s = re.search(r"xcursor-size\s+(\d+)", block)
    return (t.group(1) if t else None), (int(s.group(1)) if s else None)


def set_key(text, key, value, section=None):
    """Pone `key=value` en el archivo. Si la clave existe, la reemplaza; si no,
    la añade al final de `section` (o al final del archivo)."""
    line = "%s=%s" % (key, value)
    pat = re.compile(r"^%s=.*$" % re.escape(key), re.M)
    if pat.search(text):
        return pat.sub(line, text, count=1)
    if section is not None:
        head = re.search(r"^\[%s\]\s*$" % re.escape(section), text, re.M)
        if head:
            end = text.find("\n", head.end())
            if end < 0:
                return text + "\n" + line + "\n"
            return text[:end + 1] + line + "\n" + text[end + 1:]
    if text and not text.endswith("\n"):
        text += "\n"
    return text + line + "\n"


def atomic_write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
    os.replace(tmp, path)


def read_or_empty(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            return fh.read()
    except FileNotFoundError:
        return None


def sync_gtk(path, theme, size, dry, log):
    cur = read_or_empty(path)
    if cur is None:
        log("%s: no existe, se omite" % path)
        return
    new = cur
    if theme is not None:
        new = set_key(new, "gtk-cursor-theme-name", theme, "Settings")
    if size is not None:
        new = set_key(new, "gtk-cursor-theme-size", str(size), "Settings")
    if new != cur:
        log("%s: actualizado" % path)
        if not dry:
            atomic_write(path, new)


def sync_index(path, theme, dry, log):
    if theme is None:
        return
    cur = read_or_empty(path)
    if cur is None:
        new = "[Icon Theme]\nInherits=%s\n" % theme
    else:
        new = set_key(cur, "Inherits", theme, "Icon Theme")
    if new != cur:
        log("%s: Inherits=%s" % (path, theme))
        if not dry:
            atomic_write(path, new)


def sync_gsettings(theme, size, dry, log):
    pairs = []
    if theme is not None:
        pairs.append(("cursor-theme", "'%s'" % theme))
    if size is not None:
        pairs.append(("cursor-size", str(size)))
    for key, val in pairs:
        cur = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", key],
                             capture_output=True, text=True).stdout.strip()
        if cur == val:
            continue
        log("gsettings %s: %s -> %s" % (key, cur, val))
        if not dry:
            subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", key, val],
                           check=False)


def main(argv):
    dry = "--dry" in argv
    home = os.path.expanduser("~")
    use_gsettings = True
    if "--home" in argv:
        home = argv[argv.index("--home") + 1]
        use_gsettings = False
    log = lambda msg: print(msg)

    kdl = os.path.join(home, ".config/niri/conf.d/cursor.kdl")
    text = read_or_empty(kdl)
    if text is None:
        raise SystemExit("no existe %s" % kdl)
    theme, size = parse_cursor(text)
    if theme is None and size is None:
        raise SystemExit("no encuentro el bloque cursor en %s" % kdl)
    log("niri: tema=%r tamaño=%r" % (theme, size))

    if theme == "":
        theme = None
    sync_gtk(os.path.join(home, ".config/gtk-3.0/settings.ini"), theme, size, dry, log)
    sync_gtk(os.path.join(home, ".config/gtk-4.0/settings.ini"), theme, size, dry, log)
    sync_index(os.path.join(home, ".icons/default/index.theme"), theme, dry, log)
    if use_gsettings:
        sync_gsettings(theme, size, dry, log)


if __name__ == "__main__":
    main(sys.argv)
