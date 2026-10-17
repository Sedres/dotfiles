#!/usr/bin/env python3
"""niri-dump.py <cfg_dir>

Vuelca la estructura de los conf.d/*.kdl de niri como JSON para el panel de
configuración:  { "<archivo>": { "<bloques/ruta>": { "<clave>": <valor> } } }

Solo parsea lo mínimo necesario para editar (bloques con llaves, propiedades
`clave valor`, flags pelados, bloques en una sola línea) y se salta los
string crudos (custom-shader r"...").
"""
import json
import os
import re
import sys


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


def parse_value(rest: str):
    rest = rest.strip()
    # `"string"` simple
    if len(rest) >= 2 and rest.startswith('"') and rest.endswith('"') and '"' not in rest[1:-1]:
        return rest[1:-1]
    toks = rest.split()
    if len(toks) == 1:
        t = toks[0]
        if t == "true":
            return True
        if t == "false":
            return False
        try:
            if re.fullmatch(r"-?\d+", t):
                return int(t)
            if re.fullmatch(r"-?\d+(\.\d+)?", t):
                return float(t)
        except ValueError:
            pass
        return t
    # Varios tokens (p. ej. `offset x=0 y=6`): crudo
    return rest


def parse_file(path: str) -> dict:
    out: dict = {}
    try:
        with open(path, encoding="utf-8") as f:
            lines = f.read().splitlines()
    except OSError:
        return out
    stack: list = []
    rawstr = False
    for line in lines:
        st = line.strip()
        if rawstr:
            if '"' in st:
                rawstr = False
            continue
        if not st or st.startswith("//"):
            continue

        # Bloque completo en una sola línea: `name { k v; }`
        m = re.match(r"^([\w-]+)\s*\{\s*(.*?)\s*\}\s*(?://.*)?$", st)
        if m:
            name, inner = m.group(1), strip_comment(m.group(2))
            stack.append(name)
            for piece in inner.split(";"):
                p = piece.strip()
                if not p:
                    continue
                pm = re.match(r"^([\w-]+)\s*(.*)$", p)
                if pm:
                    rest = pm.group(2).strip()
                    val = True if rest == "" else parse_value(rest)
                    out.setdefault("/".join(stack), {})[pm.group(1)] = val
            stack.pop()
            continue

        # Apertura de bloque multilínea
        m = re.match(r"^([\w-]+)\s*\{\s*(?://.*)?$", st)
        if m:
            stack.append(m.group(1))
            continue
        if st.startswith("}"):
            if stack:
                stack.pop()
            continue

        mm = re.match(r"^([\w-]+)\s*(.*)$", st)
        if not mm:
            continue
        rest = strip_comment(mm.group(2)).strip()
        if rest.startswith('r"'):
            if rest.count('"') < 2:
                rawstr = True
            continue
        blockpath = "/".join(stack) if stack else "_"
        val = True if rest == "" else parse_value(rest)
        out.setdefault(blockpath, {})[mm.group(1)] = val
    return out


def main() -> int:
    cfgdir = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.config/niri")
    result: dict = {}
    cdir = os.path.join(cfgdir, "conf.d")
    if os.path.isdir(cdir):
        for name in sorted(os.listdir(cdir)):
            if name.endswith(".kdl"):
                result[name] = parse_file(os.path.join(cdir, name))
    json.dump(result, sys.stdout)
    return 0


if __name__ == "__main__":
    sys.exit(main())