pragma Singleton

import Quickshell
import QtQuick

// Catálogo de temas de la shell.
//
// Un tema es el MODO VISUAL: cristal o no, y el fondo. La paleta de texto,
// acento y atenuado no es del tema sino del interruptor «Seguir al fondo»
// (`colorsFromWallpaper`, en el panel de ajustes):
//   - encendido: la calcula la imagen puesta (matugen, en WallpaperColors),
//     con cualquiera de los dos temas;
//   - apagado: Clásico pone su paleta fija; Liquid glass conserva la del usuario.
//
// `Clásico` (default) es el único tema de serie; el resto lo personaliza cada uno.
// Los mandos del cristal (`opacity`, `border`, `highlight`, `tint`, `blur`) van
// en los dos, así al encender el cristal en Clásico hay valores razonables.
//
// El tema se aplica escribiendo en `Settings` con `setMany()`, que es donde
// viven los valores del usuario (config/settings.json). `Themes` no guarda
// estado propio: la fuente de la verdad es `Settings.theme`.
Singleton {
  id: themes

  // ---------------------------------------------------------------------------
  // Catálogo
  // ---------------------------------------------------------------------------
  // Cada entrada define el FONDO y el CRISTAL. Los colores de texto, acento y
  // atenuado solo están en las entradas que tienen paleta fija (`foreground`,
  // `accent`, `muted`); sin ellos el tema no los toca. Los mandos del cristal
  // son los de la sección «Tema y cristal» de Settings.qml.
  readonly property var catalog: [
    {
      id: "default",
      label: "Clásico",
      hint: "Sin cristal. Colores fijos, o del fondo si «Seguir al fondo» está puesto",
      background: "#000000",
      foreground: "#e8edf4",
      accent: "#6fc2ff",
      muted: "#8b95a5",
      glass: false,
      opacity: 0.68,
      border: 0.18,
      highlight: 0.10,
      tint: 0.08,
      blur: true
    },
    {
      id: "glass",
      label: "Liquid glass",
      hint: "Cristal líquido: blur, borde luminoso y paleta del usuario (o del fondo si «Seguir al fondo» está puesto)",
      background: "#0a0f14",
      glass: true,
      opacity: 0.45,
      border: 0.25,
      highlight: 0.18,
      tint: 0.12,
      blur: true
    }
  ]

  // Tema que dice `Settings`, o el único del catálogo si el nombre guardado ya
  // no existe (un tema de los que se quitaron).
  readonly property string current: {
    var id = String(Settings.theme || "")
    return themes.find(id) !== null ? id : themes.catalog[0].id
  }

  function find(id: string): var {
    var wanted = String(id || "").toLowerCase()
    for (var i = 0; i < themes.catalog.length; i++) {
      if (themes.catalog[i].id === wanted) return themes.catalog[i]
    }
    return null
  }

  // Nombres separados por espacios: es lo que devuelve `tema list` y lo que
  // espera un script que quiera recorrerlos.
  function names(): string {
    return themes.catalog.map(function(t) { return t.id }).join(" ")
  }

  function describe(): string {
    return themes.catalog.map(function(t) {
      return t.id + " — " + t.label
    }).join("\n") + "\nactual: " + themes.current
  }

  // ---------------------------------------------------------------------------
  // Aplicar
  // ---------------------------------------------------------------------------
  // Devuelve siempre una cadena: el IPC de Quickshell exige un valor de vuelta
  // y así `tema glass` contesta si salió bien o si el nombre no existe, en vez
  // de fallar en silencio.
  function apply(id: string): string {
    var name = String(id || "").trim().toLowerCase()
    if (name === "" || name === "list") return themes.describe()
    if (name === "current") return themes.current

    var t = themes.find(name)
    if (t === null) {
      return "tema desconocido: " + id + "\n" + themes.describe()
    }

    // El tema manda sobre el cristal y el fondo. Los colores de texto, acento y
    // atenuado no dependen del tema sino del interruptor «Seguir al fondo»
    // (`colorsFromWallpaper`), igual para los dos:
    //   - encendido: los calcula la imagen puesta, también en Clásico;
    //   - apagado: Clásico pone su paleta fija; Liquid glass conserva la del
    //     usuario, que es lo que se ha elegido a mano.
    var valores = {
      theme: t.id,
      glass: t.glass,
      glassOpacity: t.opacity,
      glassBorder: t.border,
      glassHighlight: t.highlight,
      glassTint: t.tint,
      glassBlur: t.blur,
      background: t.background
    }
    if (!Settings.colorsFromWallpaper && t.foreground !== undefined) {
      valores.foreground = t.foreground
      valores.accent = t.accent
      valores.muted = t.muted
    }
    Settings.setMany(valores)
    // Escritorio entero (kitty, GTK, bordes de niri). «default» restaura lo que
    // había antes del primer tema; cualquier otro lo aplica sobre eso.
    Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/theme-system.sh"), t.id])
    // Con «Seguir al fondo» encendido, la paleta se recalcula ya con la imagen
    // que hay puesta, sin esperar a un cambio de fondo.
    if (Settings.colorsFromWallpaper) WallpaperColors.apply(false)
    return "tema: " + t.id
  }
}
