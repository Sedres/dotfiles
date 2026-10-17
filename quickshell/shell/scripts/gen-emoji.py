#!/usr/bin/env python3
# Genera services/EmojiData.qml a partir de las fuentes oficiales de Unicode:
#   emoji-test.txt (lista ordenada + grupos)  — https://unicode.org/Public/emoji/<ver>/emoji-test.txt
#   es.xml + es-derived.xml (nombres y palabras clave en español) — CLDR
#     https://github.com/unicode-org/cldr/.../common/annotations{,Derived}/es.xml
#
#   python3 gen-emoji.py emoji-test.txt es.xml es-derived.xml EmojiData.qml
#
# Decisiones:
#  - Solo `fully-qualified` (el set RGI: lo que toda fuente decente pinta).
#  - Sin variantes con tono de piel (U+1F3FB–U+1F3FF): ×5 por gesto y el
#    selector no tiene conmutador de tono; queda la base amarilla.
#  - Sin grupo `Component` (tonos, pelos, ZWJ sueltos: no son emojis usables).
#  - Keywords = nombre CLDR en español (tts) + palabras clave; si un emoji no
#    tiene anotación en español, el nombre inglés de emoji-test como respaldo.
import sys, re, xml.etree.ElementTree as ET

GROUPS = [
    ("Smileys & Emotion", "smileys", "Caras"),
    ("People & Body", "people", "Gente"),
    ("Animals & Nature", "nature", "Naturaleza"),
    ("Food & Drink", "food", "Comida"),
    ("Travel & Places", "travel", "Viajes"),
    ("Activities", "activities", "Ocio"),
    ("Objects", "objects", "Objetos"),
    ("Symbols", "symbols", "Símbolos"),
    ("Flags", "flags", "Banderas"),
]
GID = {g: (i, n) for g, i, n in GROUPS}
TONES = set(range(0x1F3FB, 0x1F400))


def parse_annotations(path, out):
    tree = ET.parse(path)
    for a in tree.getroot().iter("annotation"):
        cp = a.get("cp")
        if not cp:
            continue
        txt = (a.text or "").strip().lower()
        if not txt:
            continue
        if a.get("type") == "tts":
            out.setdefault(cp, set()).add(txt)
        else:
            for kw in txt.split("|"):
                kw = kw.strip()
                if kw:
                    out.setdefault(cp, set()).add(kw)


def main(test_path, es_path, der_path, out_path):
    kw = {}
    parse_annotations(es_path, kw)
    parse_annotations(der_path, kw)

    cats = {i: [] for _, i, _ in GROUPS}
    group = None
    n_skip_tone, n_total = 0, 0
    for line in open(test_path, encoding="utf-8"):
        line = line.strip()
        m = re.match(r"#\s*group:\s*(.+)$", line)
        if m:
            group = m.group(1)
            continue
        if not line or line.startswith("#"):
            continue
        parts = line.split(";")
        if len(parts) < 2:
            continue
        status = parts[1].split("#")[0].strip()
        if status != "fully-qualified" or group == "Component" or group not in GID:
            continue
        cps = [int(x, 16) for x in parts[0].split()]
        if any(c in TONES for c in cps):
            n_skip_tone += 1
            continue
        char = "".join(chr(c) for c in cps)
        comment = line.split("#", 1)[1] if "#" in line else ""
        # "# 😀 E1.0 grinning face" -> nombre inglés, SOLO de respaldo
        en = re.sub(r"^[^\s]+\s+E[\d.]+\s+", "", comment.strip()).lower()
        if char in kw:
            phrases = kw[char]
        elif en:
            phrases = {en}
        else:
            phrases = set()
        # Palabras sueltas y sin repetir: la búsqueda es por subcadena, así que
        # "cara sonriendo con la boca abierta" vale como palabras.
        words = set()
        for p in phrases:
            for w in p.replace("|", " ").split():
                words.add(w)
        n_total += 1
        cats[GID[group][0]].append((char, " ".join(sorted(words))))

    def qml_str(s):
        return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

    with open(out_path, "w", encoding="utf-8") as f:
        f.write("""pragma Singleton

import Quickshell
import QtQuick

// Catálogo de emojis del selector (Mod+.).
// *** FICHERO GENERADO — no editar a mano ***
//   Generado con scripts/gen-emoji.py desde:
//     emoji-test.txt (Emoji 16.0) + CLDR es.xml + es-derived.xml
//   Solo `fully-qualified`, sin tonos de piel ni grupo Component. Las palabras
//   clave están en español (CLDR); la búsqueda ignora acentos/mayúsculas.
//   Los caracteres se pintan con "Noto Color Emoji" (instalada).
Singleton {
  id: root

  readonly property var groups: [
""")
        for gname, gid, glabel in GROUPS:
            items = cats[gid]
            f.write(f'    {{ id: "{gid}", name: "{glabel}", items: [\n')
            for char, words in items:
                f.write(f"      [{qml_str(char)}, {qml_str(words)}],\n")
            f.write("    ]},\n")
        f.write("  ]\n}\n")
    print(f"emojis: {n_total} (tonos saltados: {n_skip_tone})")


main(*sys.argv[1:5])
