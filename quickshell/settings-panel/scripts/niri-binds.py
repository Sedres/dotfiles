#!/usr/bin/env python3
"""Editor de los `binds` de niri: lee y escribe keybinds.kdl conservando TODO
lo que no toca.

POR QUÉ EXISTE, en vez de usar el motor genérico `niri-dump.py`/`niri-set.py`:
aquel entiende ajustes con la forma `clave valor`, y un bind no es eso. Un bind
es `Tecla flags... { acción; }`, con un cuerpo entre llaves, una lista de
acciones separadas por `;` y un puñado de flags con nombre (`allow-when-locked`,
`cooldown-ms`, `repeat`, `hotkey-overlay-title`…). El motor genérico no lo puede
ni leer ni reescribir sin destrozarlo, así que los binds tienen su propio
lector/escritor.

LO QUE PRESERVA: comentarios, líneas en blanco, la cabecera `binds {`, el cierre
y el ORDEN de los binds. Solo se reescribe la línea (o líneas) del bind que se
cambia. Al reescribir un bind se conserva el comentario de cola de la línea
(`// pegado a los bordes`), que es donde vive la mitad de la explicación.

COMANDOS (todos imprimen a stdout el dump nuevo, en JSON, para que el panel no
tenga que releer el archivo):

    niri-binds.py dump   <archivo>
    niri-binds.py set    <archivo> <linea> <json>
    niri-binds.py add    <archivo> <json>
    niri-binds.py remove <archivo> <linea>

`<linea>` es la línea 1-based donde EMPIEZA el bind, tal y como la devuelve
`dump`. Las escrituras son atómicas (tmp + os.replace).
"""

import json
import os
import re
import sys

# ── Tokenización ────────────────────────────────────────────────────────────
# Dos funciones y no una porque cada una resuelve un problema distinto:
# `split_statements` parte el CUERPO por `;` (fuera de comillas), y `tokenize`
# parte una frase por espacios (fuera de comillas, y pegando el trozo citado a
# la palabra que lleva el `=`, que es como se leen los flags).


SAFE_KEY_RE = re.compile(r"^[\w.:+-]+$")
SAFE_CMD_RE = re.compile(r"^[A-Za-z0-9_-]+$")
DANGEROUS_CHARS = set(";\n\r{}")


def validate_payload(payload):
    if not isinstance(payload, dict):
        raise ValueError("payload debe ser un objeto JSON")
    key = payload.get("key", "")
    if not isinstance(key, str) or not SAFE_KEY_RE.match(key):
        raise ValueError("key invalida: %r" % key)
    flags = payload.get("flags", {})
    if not isinstance(flags, dict):
        raise ValueError("flags debe ser un objeto")
    if "cooldownMs" in flags and flags["cooldownMs"] is not None:
        if isinstance(flags["cooldownMs"], bool) or not isinstance(flags["cooldownMs"], int):
            raise ValueError("cooldownMs debe ser entero o null")
    for b in ("allowWhenLocked", "allowInhibiting", "repeat"):
        if b in flags and flags[b] is not None and not isinstance(flags[b], bool):
            raise ValueError("%s debe ser booleano" % b)
    for b in ("overlayMode", "overlayText"):
        if b in flags and flags[b] is not None and not isinstance(flags[b], str):
            raise ValueError("%s debe ser texto" % b)
    actions = payload.get("actions", [])
    if not isinstance(actions, list):
        raise ValueError("actions debe ser una lista")
    for a in actions:
        if not isinstance(a, dict):
            raise ValueError("cada accion debe ser un objeto")
        kind = a.get("kind", "niri")
        if kind not in ("spawn", "spawn-sh", "niri"):
            raise ValueError("kind de accion no permitido: %r" % kind)
        command = a.get("command", "")
        if kind in ("spawn", "spawn-sh"):
            if command and not isinstance(command, str):
                raise ValueError("command debe ser texto")
        else:
            if not isinstance(command, str) or not SAFE_CMD_RE.match(command):
                raise ValueError("comando de accion invalido: %r" % command)
        args = a.get("args", [])
        if not isinstance(args, list) or not all(isinstance(x, str) for x in args):
            raise ValueError("args debe ser lista de texto")
        if kind == "niri":
            for arg in args:
                if any(c in arg for c in DANGEROUS_CHARS):
                    raise ValueError("argumento de accion no permitido: %r" % arg)


def tokenize(s):
    """Parte una frase por espacios. Las comillas se despojan y su contenido
    queda pegado al token (para `clave="valor con espacios"`). Los `//` cortan:
    lo que venga detrás es comentario."""
    toks = []
    cur = None
    i = 0
    n = len(s)
    while i < n:
        c = s[i]
        if c in " \t\r\n":
            if cur is not None:
                toks.append("".join(cur))
                cur = None
            i += 1
            continue
        if c == "/" and i + 1 < n and s[i + 1] == "/":
            break
        if cur is None:
            cur = []
        if c == '"':
            i += 1
            while i < n:
                if s[i] == "\\" and i + 1 < n:
                    # Desescapa \" \\ \n \t y deja el carácter crudo.
                    nxt = s[i + 1]
                    cur.append({"n": "\n", "t": "\t"}.get(nxt, nxt))
                    i += 2
                    continue
                if s[i] == '"':
                    i += 1
                    break
                cur.append(s[i])
                i += 1
            continue
        cur.append(c)
        i += 1
    if cur is not None:
        toks.append("".join(cur))
    return toks


def split_statements(s):
    """Parte un cuerpo de bind por `;` que estén fuera de comillas."""
    out = []
    cur = []
    i = 0
    n = len(s)
    while i < n:
        c = s[i]
        if c == '"':
            cur.append(c)
            i += 1
            while i < n:
                cur.append(s[i])
                if s[i] == "\\" and i + 1 < n:
                    cur.append(s[i + 1])
                    i += 2
                    continue
                if s[i] == '"':
                    i += 1
                    break
                i += 1
            continue
        if c == ";":
            out.append("".join(cur))
            cur = []
            i += 1
            continue
        if c == "/" and i + 1 < n and s[i + 1] == "/":
            while i < n and s[i] != "\n":
                i += 1
            continue
        cur.append(c)
        i += 1
    if "".join(cur).strip():
        out.append("".join(cur))
    return [st.strip() for st in out if st.strip()]


def split_bind(text):
    """Separa un bind en (cabecera, cuerpo). La cabecera es lo de antes de la
    primera `{`; el cuerpo, lo de dentro. Devuelve (None, None) si no hay llaves."""
    start = None
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if c == '"':
            i += 1
            while i < n:
                if text[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if text[i] == '"':
                    i += 1
                    break
                i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c == "{":
            start = i
            break
        i += 1
    if start is None:
        return None, None
    depth = 0
    end = None
    i = start
    while i < n:
        c = text[i]
        if c == '"':
            i += 1
            while i < n:
                if text[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if text[i] == '"':
                    i += 1
                    break
                i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                end = i
                break
        i += 1
    if end is None:
        return None, None
    return text[:start], text[start + 1:end]


# ── Flags ───────────────────────────────────────────────────────────────────


def parse_flags(tokens):
    """de la lista de tokens que siguen a la tecla, saca el dict de flags. Solo
    se entienden los que niri documenta para un bind; lo demás se ignora (y por
    tanto NO se reescribe, pero tampoco se pierde si no se toca ese bind)."""
    flags = {
        "allowWhenLocked": False,
        "allowInhibiting": True,
        "repeat": True,
        "cooldownMs": None,
        "overlayMode": "auto",
        "overlayText": "",
    }
    for tok in tokens:
        if "=" not in tok:
            continue
        name, value = tok.split("=", 1)
        if name == "allow-when-locked":
            flags["allowWhenLocked"] = value == "true"
        elif name == "allow-inhibiting":
            flags["allowInhibiting"] = value == "true"
        elif name == "repeat":
            flags["repeat"] = value == "true"
        elif name == "cooldown-ms":
            try:
                flags["cooldownMs"] = int(value)
            except ValueError:
                pass
        elif name == "hotkey-overlay-title":
            if value == "null":
                flags["overlayMode"] = "hidden"
            else:
                flags["overlayMode"] = "custom"
                flags["overlayText"] = value
    return flags


def dump_flags(flags):
    """flags -> los tokens del header, en un orden estable."""
    out = []
    if flags.get("allowWhenLocked"):
        out.append("allow-when-locked=true")
    if not flags.get("allowInhibiting", True):
        out.append("allow-inhibiting=false")
    cm = flags.get("cooldownMs")
    if cm is not None:
        out.append("cooldown-ms=%d" % int(cm))
    if not flags.get("repeat", True):
        out.append("repeat=false")
    mode = flags.get("overlayMode", "auto")
    if mode == "hidden":
        out.append("hotkey-overlay-title=null")
    elif mode == "custom":
        out.append('hotkey-overlay-title=%s' % kdl_str(flags.get("overlayText", "")))
    return out


# ── Acciones ────────────────────────────────────────────────────────────────


def kdl_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def parse_actions(body):
    actions = []
    for stmt in split_statements(body):
        toks = tokenize(stmt)
        if not toks:
            continue
        command = toks[0]
        args = toks[1:]
        if command == "spawn":
            kind = "spawn"
        elif command == "spawn-sh":
            kind = "spawn-sh"
        else:
            kind = "niri"
        actions.append({"command": command, "args": args, "kind": kind})
    return actions


def dump_action(action):
    kind = action.get("kind", "niri")
    command = action.get("command", "")
    if kind in ("spawn", "spawn-sh") and not command:
        command = kind
    args = action.get("args", []) or []
    if kind in ("spawn", "spawn-sh"):
        return " ".join([command] + [kdl_str(a) for a in args]) + ";"
    # Acciones de niri: los argumentos no se entrecomillan salvo que lleven
    # espacios o caracteres especiales, para no romper los identificadores/numeros.
    safe_args = []
    for a in args:
        if any(c in a for c in DANGEROUS_CHARS):
            raise ValueError("argumento de accion no permitido: %r" % a)
        if (" " in a) or ('"' in a) or ("\\" in a):
            safe_args.append(kdl_str(a))
        else:
            safe_args.append(a)
    return " ".join([command] + safe_args) + ";"


# ── El archivo ──────────────────────────────────────────────────────────────

CATEGORY_RE = re.compile(r"^\s*//\s*[─—-]+\s*(.+?)\s*[─—-]+\s*$")


def parse(text):
    """Devuelve (categorias, binds). Cada bind lleva `line` (1-based del inicio)
    y `end` (1-based exclusivo)."""
    lines = text.split("\n")
    binds = []
    categories = []
    in_binds = False
    category = ""
    i = 0
    n = len(lines)
    while i < n:
        line = lines[i]
        stripped = line.strip()
        if not in_binds:
            if re.match(r"^\s*binds\b.*\{", line):
                in_binds = True
            i += 1
            continue
        if stripped == "":
            i += 1
            continue
        if stripped.startswith("//"):
            m = CATEGORY_RE.match(line)
            if m:
                category = m.group(1)
                if category not in categories:
                    categories.append(category)
            i += 1
            continue
        if stripped.startswith("}"):
            # cierre del bloque binds (el cierre de un bind lo consume el bucle
            # de abajo, así que aquí solo se llega al de verdad).
            in_binds = False
            i += 1
            continue

        # Empieza un bind: junta líneas hasta cerrar las llaves.
        buf = []
        depth = 0
        j = i
        while j < n:
            buf.append(lines[j])
            depth += lines[j].count("{") - lines[j].count("}")
            j += 1
            if depth <= 0 and "{" in "".join(buf):
                break
        text_bind = "\n".join(buf)
        header, body = split_bind(text_bind)
        if header is None:
            i = j
            continue
        htoks = tokenize(header)
        key = htoks[0] if htoks else ""
        flags = parse_flags(htoks[1:])
        actions = parse_actions(body)
        binds.append({
            "line": i + 1,
            "end": j + 1,
            "key": key,
            "flags": flags,
            "actions": actions,
            "category": category,
        })
        i = j
    return categories, binds


def read(path):
    with open(path, "r", encoding="utf-8") as fh:
        return fh.read()


def write(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
    os.replace(tmp, path)


def render_bind(key, flags, actions):
    """Un bind -> su línea."""
    parts = [key] + dump_flags(flags)
    body = " ".join(dump_action(a) for a in actions) if actions else ""
    if body:
        return "    %s { %s }" % (" ".join(parts), body)
    return "    %s { }" % " ".join(parts)


def bind_of_payload(payload):
    return (
        payload.get("key", ""),
        payload.get("flags", {}),
        payload.get("actions", []),
    )


def out(categories, binds):
    print(json.dumps({"categories": categories, "binds": binds},
                     ensure_ascii=False))


def tail_comment(line):
    """Lo que hay tras la última `}` de la línea, si es un comentario. Es donde
    viven las notas (`// pegado a los bordes`), y hay que devolverlas."""
    idx = line.rfind("}")
    if idx < 0:
        return ""
    tail = line[idx + 1:]
    return tail if "//" in tail else ""


# ── Comandos ────────────────────────────────────────────────────────────────


def cmd_dump(path):
    categories, binds = parse(read(path))
    out(categories, binds)


def cmd_set(path, line, payload):
    validate_payload(payload)
    text = read(path)
    cat, binds = parse(text)
    target = None
    for b in binds:
        if b["line"] == line:
            target = b
            break
    if target is None:
        raise SystemExit("no hay ningún bind en la línea %s" % line)
    lines = text.split("\n")
    last = lines[target["end"] - 2]
    comment = tail_comment(last)
    key, flags, actions = bind_of_payload(payload)
    new_lines = [render_bind(key, flags, actions) + comment]
    lines[target["line"] - 1:target["end"] - 1] = new_lines
    write(path, "\n".join(lines))
    cmd_dump(path)


def cmd_remove(path, line):
    text = read(path)
    cat, binds = parse(text)
    target = None
    for b in binds:
        if b["line"] == line:
            target = b
            break
    if target is None:
        raise SystemExit("no hay ningún bind en la línea %s" % line)
    lines = text.split("\n")
    del lines[target["line"] - 1:target["end"] - 1]
    write(path, "\n".join(lines))
    cmd_dump(path)


def cmd_add(path, payload):
    validate_payload(payload)
    text = read(path)
    cat, binds = parse(text)
    lines = text.split("\n")
    key, flags, actions = bind_of_payload(payload)
    category = payload.get("category", "")
    new_line = render_bind(key, flags, actions)

    insert_at = None
    same = [b for b in binds if b["category"] == category]
    if same:
        insert_at = same[-1]["end"] - 1  # 0-based: justo tras el último
    else:
        # Antes del `}` que cierra el bloque binds.
        for k in range(len(lines) - 1, -1, -1):
            if lines[k].strip() == "}":
                insert_at = k
                break
    if insert_at is None:
        insert_at = len(lines)
    lines.insert(insert_at, new_line)
    write(path, "\n".join(lines))
    cmd_dump(path)


def main(argv):
    if len(argv) < 3:
        raise SystemExit(__doc__)
    command = argv[1]
    path = argv[2]
    try:
        if command == "dump":
            cmd_dump(path)
        elif command == "set":
            cmd_set(path, int(argv[3]), json.loads(argv[4]))
        elif command == "remove":
            cmd_remove(path, int(argv[3]))
        elif command == "add":
            cmd_add(path, json.loads(argv[3]))
        else:
            raise SystemExit("comando desconocido: %s" % command)
    except (ValueError, KeyError, TypeError) as e:
        raise SystemExit("entrada invalida: %s" % e)


if __name__ == "__main__":
    main(sys.argv)
