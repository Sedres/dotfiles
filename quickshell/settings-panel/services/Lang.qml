pragma Singleton

import Quickshell
import QtQuick

import "../util/I18nDict.js" as Dict

// Idioma del panel. Es el MISMO que el de la shell: se lee de su
// settings.json (que este panel ya lee para los valores), así que cambiarlo
// en un sitio cambia los dos. `ShellConfig.values` avisa en cada recarga,
// así que el cambio llega en caliente.
//
// SIN `import qs.services` (ver la cabecera de ConfigPanel.qml): este módulo
// se importa a sí mismo y el panel deja de cargar.
Singleton {
  id: root

  // El idioma se lee de SU CLAVE en `ShellConfig.values`, no pasando por
  // `ShellConfig.valueOf`. Aquella consulta `defs` (para sacar el valor por
  // defecto), y `defs` llama a `Lang.tr` en cada etiqueta suya, así que
  // `Lang` → `valueOf` → `defs` → `Lang` era un ciclo de bindings: el motor
  // avisaba «Binding loop detected for property "defs"» ~18 veces por segundo
  // (147 avisos en 8 s de arranque) y lo pagaba reevaluando el catálogo entero,
  // con él todas las bindings que leen `defs` —`clustersOf`, `looseOf`,
  // `visibleDefs`…— y de paso las filas. Leer la clave a secas no toca `defs` y
  // rompe el ciclo.
  //
  // No hacen falta las `Connections` que había: `ShellConfig.values` es un
  // `property var` y esta binding es reactiva a cada reasignación suya. Las de
  // antes, además, asignaban `root.lang`, que rompe una binding declarativa: a
  // la primera recarga el idioma dejaba de seguir al valor.
  //
  // Si la clave todavía no está —el JSON se lee al arrancar— cae en "es", el
  // mismo fallback que daba `valueOf`.
  property string lang: {
    var v = ShellConfig.values["language"]
    return (v === undefined || v === null || v === "") ? "es" : String(v)
  }

  function tr(key: string): string {
    var l = root.lang === "en" ? "en" : "es"
    var e = Dict.STRINGS[key]
    if (e === undefined) return key
    var v = e[l]
    if (v === undefined || v === "") v = e.es
    return v === undefined ? key : String(v)
  }

  function trf(key: string, params: var): string {
    var s = root.tr(key)
    if (params === undefined || params === null) return s
    for (var k in params)
      s = s.split("{" + k + "}").join(String(params[k]))
    return s
  }
}
