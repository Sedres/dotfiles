#!/usr/bin/env python3
# ============================================================================
#  paleta-matugen.py <kitty|foot|starship|all>
#
#  Núcleo ÚNICO del color de la terminal. Calcula la paleta a partir de matugen
#  y la vuelca al formato que se le pida, para que kitty, foot y el prompt de
#  starship no divergan: los tres beben de aquí. `all` escribe los tres de una
#  sola pasada de matugen (es lo que usa accent-system.sh).
#
#  De dónde salen los colores
#  --------------------------
#  Se lee el fondo y los ajustes de esquema de settings.json (los mismos que usa
#  WallpaperColors) y se corre matugen en dos pasos, igual que la shell:
#
#    1. `scheme-smart`: sirve para saber si la imagen TIENE color. Si su acento
#       sale neutro (croma <= 8) el fondo es blanco y negro y se usa ese esquema
#       neutro tal cual, para que la terminal no salga azul de la nada.
#    2. Si tiene color, se corre con el tipo del usuario (`tonal-spot`/`vibrant`).
#
#  Qué se pinta
#  ------------
#  · Fondo, texto, cursor/selección y bordes: papeles de Material (background,
#    on_background, primary, outline_variant...).
#  · Los 16 colores ANSI: matices SEMÁNTICOS fijos (rojo=rojo, verde=verde...) y
#    saturación tomada del acento, para que la paleta siga el tono del fondo sin
#    volver ilegible un `ls`. Si el fondo es gris, salen grises. No se giran los
#    matices a propósito: un «rojo» que fuera azul según el fondo rompería los
#    colores de git/diff.
#  · starship: no pinta NADA; vuelca el esquema ENTERO al bloque [palettes.ii]
#    de starship.toml, con el nombre que matugen le da a cada papel. El prompt
#    elige de ahí por nombre (`bg:surface_container_high`, `fg:on_surface`…), así
#    que sigue el fondo como el resto del escritorio sin un solo hex escrito a
#    mano que se quede viejo. Se escribe en `all` y no en un script aparte como
#    kitty/foot porque starship no tiene proceso al que avisar: relee su
#    configuración en cada prompt, y el color nuevo sale en el siguiente Enter.
#
#  Lo llama kitty-matugen.sh, y accent-system.sh con `all`.
#
#  Para probar sin tocar lo real:
#    PALETA_SETTINGS=/ruta/settings.json   (fichero de ajustes a usar)
#    KITTY_MATUGEN_OUT=/ruta/theme.conf    (destino de kitty)
#    FOOT_MATUGEN_OUT=/ruta/foot.ini       (destino de foot)
#    STARSHIP_MATUGEN_OUT=/ruta/starship.toml (destino del prompt)
# ============================================================================
import colorsys
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
SETTINGS = (os.environ.get("PALETA_SETTINGS")
            or os.environ.get("KITTY_MATUGEN_SETTINGS")
            or os.path.join(HOME, ".config/quickshell/shell/config/settings.json"))
KITTY_OUT = os.environ.get("KITTY_MATUGEN_OUT") or os.path.join(HOME, ".config/kitty/theme.conf")
FOOT_OUT = os.environ.get("FOOT_MATUGEN_OUT") or os.path.join(HOME, ".config/foot/foot.ini")
STARSHIP_OUT = os.environ.get("STARSHIP_MATUGEN_OUT") or os.path.join(HOME, ".config/starship.toml")
VESKTOP_OUT = os.environ.get("VESKTOP_MATUGEN_OUT") or os.path.join(HOME, ".config/vesktop/themes/matugen.css")
VESKTOP_TPL = os.environ.get("VESKTOP_MATUGEN_TPL") or os.path.join(HOME, ".config/matugen/templates/vesktop-theme.css")
VESKTOP_VENDOR = [os.path.join(HOME, ".config/matugen/templates/vendor", f) for f in ("midnight.css",)]

TIPOS = ("tonal-spot", "vibrant")
PREFER = ("dominant", "value", "lightness", "darkness", "saturation")
HUES = {"red": 0.00, "yellow": 0.13, "green": 0.35, "cyan": 0.52, "blue": 0.61, "magenta": 0.86}


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def hexs(r, g, b):
    clamp = lambda v: max(0, min(255, round(v)))
    return "#%02x%02x%02x" % (clamp(r), clamp(g), clamp(b))


def role(col, name, default="#000000"):
    e = col.get(name) or {}
    t = e.get("dark") or e.get("default") or {}
    return t.get("color") or default


def matugen(wall, tipo, prefer, typ):
    cmd = ["matugen", "image", wall, "--json", "hex", "--mode", "dark", "--type", "scheme-" + typ]
    cmd += ["--source-color-index", "0"] if prefer == "dominant" else ["--prefer", prefer]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0 or not r.stdout.strip():
        raise RuntimeError(r.stderr.strip() or "matugen falló")
    return json.loads(r.stdout)["colors"]


def build():
    try:
        s = json.load(open(SETTINGS, encoding="utf-8"))
    except Exception as e:
        raise RuntimeError(f"no puedo leer settings.json ({e})")
    wall = str(s.get("wallpaper", ""))
    tipo = str(s.get("colorSchemeType", "tonal-spot"))
    prefer = str(s.get("colorSchemePrefer", "dominant"))
    if tipo not in TIPOS:
        tipo = "tonal-spot"
    if prefer not in PREFER:
        prefer = "dominant"
    if not wall or not os.path.isfile(wall):
        raise RuntimeError("no hay fondo que leer")

    col = matugen(wall, tipo, prefer, "smart")
    pr = rgb(role(col, "primary", "#ffffff"))
    if max(pr) - min(pr) > 8:           # tiene color: manda el tipo del usuario
        col = matugen(wall, tipo, prefer, tipo)

    P = {
        "wall": os.path.basename(wall),
        "bg": role(col, "background"),
        "fg": role(col, "on_background"),
        "primary": role(col, "primary"),
        "onpri": role(col, "on_primary"),
        "ov": role(col, "outline_variant"),          # negro brillante / borde inactivo
        "osv": role(col, "on_surface_variant"),      # texto tenue
        "sv": role(col, "surface_variant"),          # fondo de pestaña inactiva
    }
    P["c0"], P["c8"], P["c7"], P["c15"] = P["bg"], P["ov"], P["osv"], P["fg"]

    # 16 ANSI: matices semánticos; saturación del acento (0 si es gris).
    _, _, ps = colorsys.rgb_to_hls(*[v / 255 for v in rgb(P["primary"])])
    S = 0.0 if ps < 0.10 else min(ps, 0.55)
    P["S"] = S

    def ansi(h, l):
        r, g, b = colorsys.hls_to_rgb(h, l, S)
        return hexs(r * 255, g * 255, b * 255)

    for k, h in HUES.items():
        P[k] = ansi(h, 0.63)
        P[k + "_b"] = ansi(h, 0.78)
    return P, col, wall


KITTY_TPL = """# ═══════════════════════════════════════════════════════════════════════════
#  Tema de kitty GENERADO por kitty-matugen.sh desde matugen. NO EDITAR A MANO.
#  Sigue el color del fondo como el resto del escritorio (niri, isla, GTK,
#  iconos, el prompt). Regenerar: kitty-matugen.sh   ·   Fondo: {wall}
# ═══════════════════════════════════════════════════════════════════════════

# The basic colors
foreground              {fg}
background              {bg}
selection_foreground    {onpri}
selection_background    {primary}

# Cursor colors
cursor                  {primary}
cursor_text_color       {onpri}

# URL underline color when hovering with mouse
url_color               {primary}

# Kitty window border colors
active_border_color     {primary}
inactive_border_color   {ov}
bell_border_color       {red}

# Tab bar colors
active_tab_foreground   {onpri}
active_tab_background   {primary}
inactive_tab_foreground {osv}
inactive_tab_background {sv}
tab_bar_background      {bg}

# The 16 terminal colors
color0  {c0}
color8  {c8}
color1  {red}
color9  {red_b}
color2  {green}
color10 {green_b}
color3  {yellow}
color11 {yellow_b}
color4  {blue}
color12 {blue_b}
color5  {magenta}
color13 {magenta_b}
color6  {cyan}
color14 {cyan_b}
color7  {c7}
color15 {c15}
"""


def foot_body(P):
    x = lambda k: P[k].lstrip("#")
    return "\n".join([
        "# >>> MATUGEN (generado por paleta-matugen.py; NO editar a mano) >>>",
        "# Fondo: " + P["wall"],
        "foreground=%s" % x("fg"),
        "background=%s" % x("bg"),
        "regular0=%s" % x("c0"),
        "regular1=%s" % x("red"),
        "regular2=%s" % x("green"),
        "regular3=%s" % x("yellow"),
        "regular4=%s" % x("blue"),
        "regular5=%s" % x("magenta"),
        "regular6=%s" % x("cyan"),
        "regular7=%s" % x("c7"),
        "bright0=%s" % x("c8"),
        "bright1=%s" % x("red_b"),
        "bright2=%s" % x("green_b"),
        "bright3=%s" % x("yellow_b"),
        "bright4=%s" % x("blue_b"),
        "bright5=%s" % x("magenta_b"),
        "bright6=%s" % x("cyan_b"),
        "bright7=%s" % x("c15"),
        "selection-foreground=%s" % x("onpri"),
        "selection-background=%s" % x("primary"),
        "urls=%s" % x("primary"),
        "# <<< MATUGEN <<<",
    ])


def write_kitty(P):
    with open(KITTY_OUT, "w", encoding="utf-8") as f:
        f.write(KITTY_TPL.format(**P))


def write_foot(P):
    import re
    txt = open(FOOT_OUT, encoding="utf-8").read()
    pat = re.compile(r"# >>> MATUGEN.*?# <<< MATUGEN <<<", re.S)
    if not pat.search(txt):
        raise RuntimeError(f"no encuentro el bloque MATUGEN en {FOOT_OUT}")
    open(FOOT_OUT, "w", encoding="utf-8").write(pat.sub(lambda _m: foot_body(P), txt, count=1))


def starship_body(col, wall):
    """El esquema entero como paleta de starship, con los nombres de matugen.

    Se vuelca TODO el esquema y no una lista corta a mano: el bloque es la
    paleta, y el prompt elige de ahí por nombre. Escribir aquí solo los cinco
    colores que hoy usa el prompt convertiría este bloque en una copia que hay
    que retocar cada vez que el prompt quiera otro papel.

    Los nombres son los de matugen sin tocar (`on_surface_variant`,
    `surface_container_high`…), que son además los que documenta M3: así el
    comentario del prompt puede decir «acento <- primary» y se sigue solo.
    """
    papeles = "\n".join(f'{n} = "{h}"' for n in sorted(col) if (h := role(col, n, None)))
    return "\n".join([
        "# >>> MATUGEN (generado por paleta-matugen.py; NO editar a mano) >>>",
        "# El esquema de Material que sale del fondo: " + os.path.basename(wall),
        "# El prompt lo usa por nombre (on_surface, primary, outline…).",
        "# Regenerar: accent-system.sh   o   paleta-matugen.py starship",
        "[palettes.ii]",
        papeles,
        "# <<< MATUGEN <<<",
    ])


def write_starship(col, wall):
    import re
    try:
        txt = open(STARSHIP_OUT, encoding="utf-8").read()
    except FileNotFoundError:
        raise RuntimeError(f"no encuentro {STARSHIP_OUT}")
    pat = re.compile(r"# >>> MATUGEN.*?# <<< MATUGEN <<<", re.S)
    if not pat.search(txt):
        raise RuntimeError(f"no encuentro el bloque MATUGEN en {STARSHIP_OUT}")
    open(STARSHIP_OUT, "w", encoding="utf-8").write(
        pat.sub(lambda _m: starship_body(col, wall), txt, count=1))


def write_vesktop(col, wall):
    import re
    try:
        partes = [open(v, encoding="utf-8").read() for v in VESKTOP_VENDOR]
        partes.append(open(VESKTOP_TPL, encoding="utf-8").read())
    except FileNotFoundError as e:
        print(f"paleta-matugen (vesktop): falta {e.filename}", file=sys.stderr)
        return
    txt = "\n\n".join(partes)
    def repl(m):
        name = m.group(1)
        h = role(col, name, None)
        if not h:
            return m.group(0)
        if m.group(2) == "rgb":
            r, g, b = rgb(h)
            return f"{r}, {g}, {b}"
        return h
    out = re.sub(r"\{\{\s*colors\.([a-zA-Z_]+)\.default\.(hex|rgb)\s*\}\}", repl, txt)
    os.makedirs(os.path.dirname(VESKTOP_OUT), exist_ok=True)
    try:
        if open(VESKTOP_OUT, encoding="utf-8").read() == out:
            return
    except FileNotFoundError:
        pass
    tmp = VESKTOP_OUT + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(out)
    os.replace(tmp, VESKTOP_OUT)


def main():
    modo = sys.argv[1] if len(sys.argv) > 1 else ""
    if modo not in ("kitty", "foot", "starship", "vesktop", "all"):
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    try:
        P, col, wall = build()
        if modo in ("kitty", "all"):
            write_kitty(P)
        if modo in ("foot", "all"):
            try:
                write_foot(P)
            except FileNotFoundError:
                if modo == "foot":
                    raise
            except Exception as e:
                if modo == "foot":
                    raise
                print(f"paleta-matugen (foot): {e}", file=sys.stderr)
        if modo in ("starship", "all"):
            try:
                write_starship(col, wall)
            except Exception as e:
                # Pedido a mano: el fallo es de quien llamó y tiene que verlo.
                # Dentro de `all` (lo automático) no: que no haya starship —o
                # que alguien le haya quitado los marcadores al fichero— no
                # puede dejar sin color a kitty y foot, que ya están escritos.
                if modo == "starship":
                    raise
                print(f"paleta-matugen (starship): {e}", file=sys.stderr)
        if modo in ("vesktop", "all"):
            try:
                write_vesktop(col, wall)
            except Exception as e:
                if modo == "vesktop":
                    raise
                print(f"paleta-matugen (vesktop): {e}", file=sys.stderr)
    except Exception as e:
        print(f"paleta-matugen ({modo}): {e}", file=sys.stderr)
        sys.exit(1)
    print(f"{modo} -> fondo {P['bg']}, acento {P['primary']} (S ANSI {P['S']:.2f})")


if __name__ == "__main__":
    main()
