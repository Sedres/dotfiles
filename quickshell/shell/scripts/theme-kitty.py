#!/usr/bin/env python3
# ============================================================================
#  theme-kitty.py
#
#  Escribe la paleta de kitty a partir del TEMA activo (fondo, texto, acento y
#  atenuado de settings.json), en vez de a partir de la imagen de fondo como
#  paleta-matugen.py. Lo usa accent-system.sh cuando el tema no es «default».
#
#  Los 16 ANSI salen de matices fijos (rojo = rojo, verde = verde…), con la
#  saturación y la claridad del tema, para que `ls`, git y el diff sigan
#  leyéndose. El azul sale del acento.
#
#  KITTY_THEME_OUT=/ruta     destino (por defecto ~/.config/kitty/theme.conf)
#  THEME_SETTINGS=/ruta      ajustes a leer (por defecto los de la shell)
# ============================================================================
import colorsys
import json
import os

HOME = os.path.expanduser("~")
SETTINGS = os.environ.get("THEME_SETTINGS") or os.path.join(
    HOME, ".config/quickshell/shell/config/settings.json")
OUT = os.environ.get("KITTY_THEME_OUT") or os.path.join(HOME, ".config/kitty/theme.conf")


def rgb(h):
    h = h.lstrip("#")[-6:]
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def hexof(c):
    return "#" + "".join("%02x" % max(0, min(255, round(v * 255))) for v in c)


def mix(a, b, t):
    return [a[i] * (1 - t) + b[i] * t for i in range(3)]


def tone(c, sat, light):
    h, _, _ = colorsys.rgb_to_hls(*c)
    return list(colorsys.hls_to_rgb(h, light, sat))


STARSHIP_OUT = os.environ.get("STARSHIP_MATUGEN_OUT") or os.path.join(HOME, ".config/starship.toml")


def write_starship(bg, fg, mu, acc):
    """El bloque [palettes.ii] del prompt con los papeles del tema. Mismo nombre
    de papeles que matugen (on_surface, primary…), así que el prompt no cambia
    de forma de uso, solo de color."""
    import re
    roles = {
        "background": hexof(bg),
        "on_background": hexof(fg),
        "surface": hexof(bg),
        "surface_container_low": hexof(mix(bg, fg, 0.04)),
        "surface_container": hexof(mix(bg, fg, 0.06)),
        "surface_container_high": hexof(mix(bg, fg, 0.09)),
        "surface_container_highest": hexof(mix(bg, fg, 0.12)),
        "on_surface": hexof(fg),
        "on_surface_variant": hexof(mu),
        "outline": hexof(mu),
        "outline_variant": hexof(mix(bg, mu, 0.5)),
        "primary": hexof(acc),
        "on_primary": hexof(bg),
        "primary_container": hexof(mix(bg, acc, 0.25)),
        "on_primary_container": hexof(fg),
        "error": "#ffb4ab",
        "error_container": "#93000a",
    }
    body = [
        "# >>> MATUGEN (generado por theme-kitty.py desde el tema activo; NO editar a mano) >>>",
        "# Regenerar: cambiar de tema en la shell.",
        "[palettes.ii]",
    ] + ['%s = "%s"' % (k, v) for k, v in roles.items()] + ["# <<< MATUGEN <<<"]
    try:
        txt = open(STARSHIP_OUT, encoding="utf-8").read()
    except FileNotFoundError:
        return
    pat = re.compile(r"# >>> MATUGEN.*?# <<< MATUGEN <<<", re.S)
    if not pat.search(txt):
        return
    nuevo = pat.sub(lambda _m: "\n".join(body), txt, count=1)
    tmp = STARSHIP_OUT + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(nuevo)
    os.replace(tmp, STARSHIP_OUT)


def main():
    with open(SETTINGS, encoding="utf-8") as fh:
        s = json.load(fh)
    bg = rgb(s.get("background") or "#090c12")
    fg = rgb(s.get("foreground") or "#e6ebf2")
    accent = rgb(s.get("accent") or "#a8b8ff")
    muted = rgb(s.get("muted") or "#7d8796")

    acc_h, _, acc_s = colorsys.rgb_to_hls(*accent)
    sat = max(0.35, min(0.75, acc_s))

    def hue(deg, light):
        return hexof(colorsys.hls_to_rgb(deg / 360, light, sat))

    black = mix(bg, fg, 0.12)
    white = mix(fg, bg, 0.08)
    ansi = {
        0: hexof(black), 8: hexof(mix(black, fg, 0.30)),
        1: hue(4, 0.66), 9: hue(4, 0.78),
        2: hue(128, 0.66), 10: hue(128, 0.78),
        3: hue(45, 0.68), 11: hue(45, 0.80),
        4: hexof(tone(accent, sat, 0.68)), 12: hexof(tone(accent, sat, 0.80)),
        5: hue(292, 0.72), 13: hue(292, 0.83),
        6: hue(186, 0.66), 14: hue(186, 0.78),
        7: hexof(white), 15: hexof(fg),
    }

    lines = [
        "# ═══════════════════════════════════════════════════════════════════════════",
        "#  Tema de kitty GENERADO por theme-kitty.py desde el tema activo de la shell.",
        "#  NO EDITAR A MANO. Volver al tema Clásico restaura el archivo original.",
        "# ═══════════════════════════════════════════════════════════════════════════",
        "",
        "foreground              %s" % hexof(fg),
        "background              %s" % hexof(bg),
        "selection_foreground    %s" % hexof(bg),
        "selection_background    %s" % hexof(accent),
        "",
        "cursor                  %s" % hexof(accent),
        "cursor_text_color       %s" % hexof(bg),
        "",
        "url_color               %s" % hexof(accent),
        "",
        "active_border_color     %s" % hexof(accent),
        "inactive_border_color   %s" % hexof(mix(bg, muted, 0.45)),
        "bell_border_color       %s" % ansi[1],
        "",
        "active_tab_foreground   %s" % hexof(bg),
        "active_tab_background   %s" % hexof(accent),
        "inactive_tab_foreground %s" % hexof(muted),
        "inactive_tab_background %s" % hexof(mix(bg, fg, 0.08)),
        "tab_bar_background      %s" % hexof(bg),
        "",
    ]
    for i in range(16):
        lines.append("color%-2d #%s" % (i, ansi[i].lstrip("#")))
    lines.append("")

    write_starship(bg, fg, muted, accent)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    tmp = OUT + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))
    os.replace(tmp, OUT)


if __name__ == "__main__":
    main()
