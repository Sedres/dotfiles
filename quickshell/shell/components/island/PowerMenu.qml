import QtQuick

import qs.services

// Menú de energía del island: fila de botones cuadrados con solo el glifo
// (Apagar, Reiniciar, Suspender, Bloquear) en el lenguaje visual de la shell
// (chips translúcidos con acento, borde que se ilumina al seleccionar).
//
// Teclado: al abrirse el menú queda enfocado con la acción segura (Bloquear)
// seleccionada; las flechas mueven la selección (al ser una fila, todas las
// flechas desplazan ±1), Intro/Espacio ejecuta la acción enfocada y Escape
// cierra el menú. El ratón sincroniza la selección con el hover. Clic en el
// hueco alrededor de los botones cierra el menú sin ejecutar nada.
//
// Glifos FontAwesome clásicos de Symbols Nerd Font (instalada). power-off
// está en Glyphs (lo usa también PowerButton); los demás son de este menú.
Item {
  id: root

  readonly property string faPower: Glyphs.faPower  // ⏻ apagar
  readonly property string faRotate: String.fromCodePoint(0xF2F1) // ↻ reiniciar
  readonly property string faMoon: String.fromCodePoint(0xF186)   // ☾ suspender
  readonly property string faLock: String.fromCodePoint(0xF023)   // 🔒 bloquear

  // Orden de navegación (fila, izquierda→derecha): Apagar, Reiniciar, Suspender, Bloquear.
  readonly property var actions: ["poweroff", "reboot", "suspend", "lock"]
  property int current: 0

  function setCurrent(i: int): void {
    root.current = Math.max(0, Math.min(root.actions.length - 1, i))
  }

  // Al abrir: toma el foco del teclado y deja seleccionada la acción SEGURA
  // (Bloquear) — un Enter/Espacio con la selección inicial no puede apagar el
  // equipo por accidente; las flechas llevan al resto de las acciones.
  onVisibleChanged: {
    if (root.visible) {
      root.current = 3
      root.forceActiveFocus()
    }
  }

  // Guard de foco (igual que el launcher): la (re)activación de la ventana al
  // conceder el teclado pisa el `forceActiveFocus` de apertura; mientras el
  // menú esté visible se re-afirma en cuanto se pierde.
  Timer {
    id: focusGuard
    interval: 60
    repeat: true
    running: root.visible
    onTriggered: {
      if (root.visible && !root.activeFocus)
        root.forceActiveFocus()
    }
  }

  // Clic fuera de los botones: solo cierra el menú.
  MouseArea {
    anchors.fill: parent
    onClicked: Power.close()
  }

  Row {
    anchors.centerIn: parent
    spacing: 12

    PowerButton {
      glyph: root.faPower; actionName: "poweroff"; destructive: true
      selected: root.current === 0
      onHovered: root.current = 0
    }
    PowerButton {
      glyph: root.faRotate; actionName: "reboot"
      selected: root.current === 1
      onHovered: root.current = 1
    }
    PowerButton {
      glyph: root.faMoon; actionName: "suspend"
      selected: root.current === 2
      onHovered: root.current = 2
    }
    PowerButton {
      glyph: root.faLock; actionName: "lock"
      selected: root.current === 3
      onHovered: root.current = 3
    }
  }

  // ── Navegación con el teclado (fila: cualquier flecha desplaza ±1) ─────────
  Keys.onLeftPressed: (e) => { e.accepted = true; root.setCurrent(root.current - 1) }
  Keys.onRightPressed: (e) => { e.accepted = true; root.setCurrent(root.current + 1) }
  Keys.onUpPressed: (e) => { e.accepted = true; root.setCurrent(root.current - 1) }
  Keys.onDownPressed: (e) => { e.accepted = true; root.setCurrent(root.current + 1) }
  Keys.onReturnPressed: (e) => { e.accepted = true; Power.perform(root.actions[root.current]) }
  Keys.onSpacePressed: (e) => { e.accepted = true; Power.perform(root.actions[root.current]) }
  Keys.onEscapePressed: (e) => { e.accepted = true; Power.close() }
}