pragma Singleton

import Quickshell
import QtQuick

import qs.services
import "../util/I18nDict.js" as Dict

// Idioma de la shell (`Settings.language`, "es" de serie).
//
// `tr(clave)` es lo que pinta el QML en vez del literal: al leer `root.lang`
// dentro, la binding que lo llama se reevalúa al cambiar de idioma y todo
// cambia en caliente, sin reiniciar. `trf` hace lo mismo sustituyendo
// `{n}`/`{q}` (plurales y búsquedas). Sin "en" cae al español (migración por
// tandas: ver la cabecera de util/I18nDict.js).
Singleton {
  id: root

  property string lang: Settings.language

  function _entry(key: string): var {
    var e = Dict.STRINGS[key]
    return e === undefined ? null : e
  }

  function tr(key: string): string {
    var l = root.lang === "en" ? "en" : "es"
    var e = root._entry(key)
    if (e === null) return key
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
