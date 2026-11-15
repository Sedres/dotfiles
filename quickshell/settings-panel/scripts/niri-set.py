#!/usr/bin/env python3
"""niri-set.py <cfg_dir> <archivo> <ruta_bloques> <clave> <token>

Reemplaza el valor de una propiedad dentro de un conf.d/*.kdl de niri,
preservando comentarios, sangría y todo lo demás.

  <ruta_bloques>  ruta de bloques separada por "/"  (p. ej. "layout/focus-ring")
                  "_" = nivel superior (sin bloque)
  <token>         texto crudo a colocar tras `key` (p. ej. 10, true, "es")

Casos especiales que soporta:
  * flag pelado (`tap`): se conserva pelado cuando el nuevo valor es true.
  * flag comentado (`// off`): se descomenta para activarlo; si se pone a
    false y estaba comentado, se queda como estaba (sin cambios).
  * clave ausente: se inserta al inicio del bloque (solo si no es `false`,
    porque por defecto un flag ya es falso).

Salida: 0 = editado o sin cambios; != 0 = error (mensaje en stderr).
"""
import os
import re
import sys
import tempfile


def strip_comment(s: str) -> str:
    """Quita un comentario // que no esté dentro de comillas."""
    in_q = False
    for i, ch in enumerate(s):
        if ch == '"':
            if i == 0 or s[i - 1] != "\\":
                in_q = not in_q
        elif ch == "/" and not in_q and i + 1 < len(s) and s[i + 1] == "/":
            return s[:i]
    return s


def find_block_range(lines, blocks):
    """Devuelve (start, end, single) de las líneas del bloque objetivo.

    start = índice de la línea `nombre {`, end = índice de la línea `}`.
    Para blocks vacío ("_") devuelve (-1, len(lines), False) = todo el archivo.
    `single=True` cuando el bloque ocupa una sola línea (`name { k v; }`).
    """
    if not blocks:
        return (-1, len(lines), False)

    stack = []
    target_open = None
    rawstr = False
    for i, raw in enumerate(lines):
        st = raw.strip()
        if rawstr:
            if '"' in st:
                rawstr = False
            continue
        if not st or st.startswith("//"):
            continue

        # Bloque en una sola línea: `name { k v; }`
        m = re.match(r"^([\w-]+)\s*\{", st)
        if m and "}" in st:
            if stack == blocks[:-1] and m.group(1) == blocks[-1]:
                return (i, i, True)
            continue  # bloque autocontenido: no altera la pila

        m = re.match(r"^([\w-]+)\s*\{\s*(?://.*)?$", st)
        if m:
            stack.append(m.group(1))
            if stack == blocks:
                target_open = i
            continue
        if st.startswith("}"):
            if target_open is not None and stack == blocks:
                return (target_open, i, False)
            if stack:
                stack.pop()
            continue
        mm = re.match(r"^([\w-]+)\s*(.*)$", st)
        if mm and mm.group(2).strip().startswith('r"'):
            rest = mm.group(2).strip()
            if rest.count('"') < 2:
                rawstr = True
    return None


def atomic_write(path, lines):
    d = os.path.dirname(path)
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".kdl-set-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write("".join(lines))
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def main() -> int:
    if len(sys.argv) != 6:
        sys.stderr.write(
            "uso: niri-set.py <cfg_dir> <archivo> <ruta_bloques> <clave> <token>\n"
        )
        return 2
    cfg_dir, fname, blockpath, key, token = sys.argv[1:6]
    if (not fname or os.path.basename(fname) != fname or "/" in fname
            or "\\" in fname or not fname.endswith(".kdl")):
        sys.stderr.write(f"nombre de archivo invalido: {fname!r}\n")
        return 2
    if not re.match(r"^[\w-]+$", key):
        sys.stderr.write(f"clave invalida: {key!r}\n")
        return 2
    if any(c in token for c in ";\n\r{}") or "//" in token:
        sys.stderr.write(f"token invalido: {token!r}\n")
        return 2
    cfg_dir = os.path.realpath(cfg_dir)
    conf_dir = os.path.realpath(os.path.join(cfg_dir, "conf.d"))
    path = os.path.realpath(os.path.join(conf_dir, fname))
    if os.path.commonpath([conf_dir, path]) != conf_dir:
        sys.stderr.write(f"ruta fuera de conf.d: {path}\n")
        return 2
    if not os.path.isfile(path):
        sys.stderr.write(f"no existe: {path}\n")
        return 2

    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines(keepends=True)

    blocks = [] if blockpath == "_" else [b for b in blockpath.split("/") if b]
    rng = find_block_range(lines, blocks)
    if rng is None:
        sys.stderr.write(f"bloque no encontrado: {blockpath} en {fname}\n")
        return 1
    start, end, single = rng

    hit = None
    # 1) ¿Existe la propiedad como línea viva dentro del bloque?
    for j in range(start + 1, end):
        st = lines[j].strip()
        if not st or st.startswith("//"):
            continue
        m = re.match(r"^([\w-]+)\s*(.*)$", st)
        if m and m.group(1) == key:
            hit = j
            break

    if single:
        # Bloque en una sola línea: `name { k v; }`
        raw = lines[start]
        nl = "\n" if raw.endswith("\n") else ""
        indent = raw[: len(raw) - len(raw.lstrip())]
        st = raw.strip()
        m = re.match(r"^([\w-]+)\s*\{\s*(.*?)\s*\}\s*(//.*)?$", st)
        name, inner, tailcmt = m.group(1), strip_comment(m.group(2)), m.group(3)
        pm = re.match(r"^\s*([\w-]+)\b\s*(.*)$", inner)
        if not pm or pm.group(1) != key:
            sys.stderr.write(f"clave no encontrada: {key}\n")
            return 1
        new_inner = key + " " + token + ";" if token != "" else key
        lines[start] = (
            indent + name + " { " + new_inner + " }"
            + ((" " + tailcmt) if tailcmt else "") + nl
        )
        atomic_write(path, lines)
        return 0

    if hit is not None:
        raw = lines[hit]
        nl = "\n" if raw.endswith("\n") else ""
        indent = raw[: len(raw) - len(raw.lstrip())]
        line = raw.strip()
        body = strip_comment(line).rstrip()
        comment = line[len(body):].strip()  # p. ej. "// nota"
        sp = body.find(" ")
        head = body if sp < 0 else body[:sp]
        rest = "" if sp < 0 else body[sp + 1:].strip()

        # flag pelado + token true -> mantener pelado; flag pelado + false -> comentar
        new_body = head
        if token == "false" and rest == "":
            new_body = "// " + head
        else:
            if not (token == "true" and rest == ""):
                new_body += " " + token
        suffix = (" " + comment) if comment else ""
        lines[hit] = indent + new_body + suffix + nl

    else:
        # 2) ¿Está como flag comentado (`// off`)?
        cmt_hit = None
        for j in range(start + 1, end):
            m = re.match(r"^(\s*)//\s*([\w-]+)\b(.*)$", lines[j])
            if not m or m.group(2) != key:
                continue
            tail = m.group(3).strip()
            # Solo cuenta como "flag desactivado" si tras la clave solo hay
            # espacio (o un comentario). `// slowdown 3.0` es una nota de
            # ejemplo, no el flag: se ignora.
            if tail != "" and not tail.startswith("//"):
                continue
            cmt_hit = (j, m)
            break

        if cmt_hit is not None:
            j, m = cmt_hit
            if token == "false":
                # ya estaba inactivo (comentado): nada que hacer
                return 0
            raw = lines[j]
            nl = "\n" if raw.endswith("\n") else ""
            indent, tail = m.group(1), m.group(3)
            new_body = key if token == "true" else key + " " + token
            lines[j] = indent + new_body + tail.rstrip() + nl

        else:
            # 3) Ausente: insertarla al inicio del bloque
            if token == "false":
                # un flag ausente ya es false por defecto
                return 0
            if start < 0:
                sys.stderr.write(f"clave no encontrada: {key}\n")
                return 1
            indent = lines[start][: len(lines[start]) - len(lines[start].lstrip())]
            new_line = indent + "    " + key
            if token != "":
                new_line += " " + token
            new_line += "\n"
            lines.insert(start + 1, new_line)

    atomic_write(path, lines)
    return 0


if __name__ == "__main__":
    sys.exit(main())
