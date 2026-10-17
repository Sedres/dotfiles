import Quickshell
import QtQuick
import qs.services
import qs.components

// Sonda TEMPORAL: geometría del editor en línea (Avanzado, título del overlay)
// y del borrador, y que la tarjeta de la categoría vuelva a su alto al cerrar.
ShellRoot {
  id: root

  property var ed: null
  property var bind: null
  property real yInicial: -1

  FloatingWindow {
    visible: true
    implicitWidth: 980
    implicitHeight: 900

    Item {
      anchors.fill: parent
      clip: true
      BindsEditor { id: list; x: 20; y: 20; width: 800 }
    }
  }

  function walk(it, fn): void {
    fn(it)
    var c = it.children
    if (c) for (var i = 0; i < c.length; i++) walk(c[i], fn)
  }

  function collect(pred): var {
    var out = []
    walk(list, function(it) { if (pred(it)) out.push(it) })
    return out
  }

  function findCard(t): var {
    var found = null
    walk(list, function(it) {
      if (found) return
      if (it.text !== undefined && typeof it.text === "string" && it.text.indexOf(t) >= 0) {
        var p = it
        while (p && p.parent !== list) p = p.parent
        found = p
      }
    })
    return found
  }

  function rows(): var {
    return collect(function(it) { return it.editing !== undefined })
  }

  function editor(lineFilter): var {
    var es = collect(function(it) {
      return it.objectName === "bindEditor" && it.bind !== null && it.bind !== undefined
             && lineFilter(it.bind.line)
    })
    return es.length > 0 ? es[0] : null
  }

  function dumpEd(tag): void {
    var card = findCard("Overlay e información")
    if (!root.ed) { console.log("PROBE " + tag + " SIN EDITOR edH=" + "?"); return }
    var c = root.ed.children[0]
    var s = "PROBE " + tag + " adv=" + root.ed.advanced
      + " ovl=" + root.ed.overlayMode
      + " edH=" + Math.round(root.ed.implicitHeight)
      + " cardH=" + (card ? Math.round(card.height) : -1)
      + " cardY=" + (card ? Math.round(card.y) : -1)
    var ch = c.children
    for (var i = 0; i < ch.length; i++)
      s += " [" + i + " " + (ch[i].visible ? "v" : "-") + " " + Math.round(ch[i].height) + "]"
    console.log(s)
  }

  Timer {
    running: true
    interval: 1200
    onTriggered: {
      var card = findCard("Overlay e información")
      root.yInicial = card ? card.y : -1
      for (var i = 0; i < BindsConfig.binds.length; i++) {
        var b = BindsConfig.binds[i]
        if ((b.category || "").indexOf("Overlay") >= 0) { root.bind = b; break }
      }
      list._toggle(root.bind.line)
    }
  }
  Timer { running: true; interval: 1900; onTriggered: { root.ed = editor(function(l) { return l > 0 }); dumpEd("abierto") } }
  Timer { running: true; interval: 2100; onTriggered: if (root.ed) root.ed.advanced = true }
  Timer { running: true; interval: 2800; onTriggered: dumpEd("avanzado") }
  Timer { running: true; interval: 3000; onTriggered: if (root.ed) root.ed.overlayMode = "custom" }
  Timer { running: true; interval: 3700; onTriggered: dumpEd("con_titulo") }
  Timer {
    running: true
    interval: 3900
    onTriggered: { if (root.ed) { root.ed.overlayMode = "auto"; root.ed.advanced = false } list._cancel() }
  }
  Timer {
    running: true
    interval: 4600
    onTriggered: {
      var rs = rows()
      var card = findCard("Overlay e información")
      console.log("PROBE fin cardH=" + (card ? Math.round(card.height) : -1)
        + " cardY=" + (card ? Math.round(card.y) : -1)
        + " fila0H=" + Math.round(rs[0].height))
      list._startAdd("Overlay e información")
    }
  }
  Timer {
    running: true
    interval: 5400
    onTriggered: {
      var d = editor(function(l) { return l <= 0 })
      var card = findCard("Overlay e información")
      console.log("PROBE borrador edH=" + (d ? Math.round(d.implicitHeight) : -1)
        + " marcoH=" + (d ? Math.round(d.parent.height) : -1)
        + " cardY=" + (card ? Math.round(card.y) : -1)
        + " (antes " + Math.round(root.yInicial) + ")")
      Qt.quit()
    }
  }
}
