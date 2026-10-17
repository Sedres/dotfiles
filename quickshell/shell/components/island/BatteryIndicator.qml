import QtQuick
import qs.services

// Indicador de batería de la vista principal del panel de ajustes rápidos.
//
// SIGUE SIN SER UN MANDO, pero deja de ser un pie de página. Antes era una
// línea minúscula y centrada (glifo de 18 + "85 %") al pie del panel: el dato
// —lo único que importa— competía en tamaño con cualquier etiqueta y se perdía
// entre los sliders. El rediseño le da la JERARQUÍA de una lectura:
//
//      (◍)  85 %                              Cargando
//      ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓░░░░░░░░░░░░░░░░░░░░░░░░░░
//
//  - Tapa de icono a la izquierda: la MISMA pieza que abre el track de los
//    sliders y las cabeceras de las hojas (círculo tenue, sin borde), para que
//    la fila pertenezca al panel. Dentro, el glifo Phosphor del nivel y, si
//    carga, el de batería con rayo.
//  - El número manda: 22 px en negrita, lo más pesado de la fila.
//  - La barra de abajo es la lectura CONTINUA (relleno del color del nivel
//    sobre una pista tenue); se anima sola cuando el nivel cambia.
//  - A la derecha, el estado en palabras —solo si aporta algo—: "Cargando" o
//    "Completa". En reposo se calla: el número ya lo dice todo.
//
// El color lo manda `Theme.batteryColor`, el mismo del arco de la isla, para
// que número, barra y arco no puedan contradecirse.
//
// NO lleva la barra compartida `LevelBar` a propósito: esa es la figura del
// DESLIZADOR (pista de 16, manija de 4 y zona de agarre) y aquí no hay nada
// que arrastrar. La lectura continua es una barra fina propia, sin manija.
Item {
  id: root

  implicitHeight: 50

  readonly property int level: Battery.level
  readonly property bool charging: Battery.charging
  readonly property bool plugged: Battery.acOnline
  readonly property color tint: Theme.batteryColor(Battery.level)

  // Tramo del 10 % al que pertenece el nivel (0..10). El icono se elige por
  // tramo porque la fuente trae una batería dibujada para cada uno: el dibujo
  // se llena de verdad con el nivel. Se redondea hacia abajo (95 % → tramo 9)
  // para que el icono nunca enseñe más carga de la que hay.
  readonly property int step: Math.max(0, Math.min(10, Math.floor(level / 10)))

  // El estado, en palabras. Solo cuando aporta: cargando, completa, o
  // enchufada pero aún sin que el kernel confirme "Charging" (mismo criterio
  // que el rayo de la isla: `acOnline || charging`). En reposo se calla.
  readonly property string stateText: {
    if (root.level >= 100 && (root.charging || root.plugged)) return "Completa"
    if (root.charging || root.plugged) return "Cargando"
    return ""
  }

  // ── Cabecera: tapa-icono + número + estado ────────────────────────────────
  Item {
    id: head
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: 34

    // Tapa circular con el glifo de la batería. Es la misma "superficie tenue"
    // que las cabeceras de las hojas (`foreground` al 9 %, sin borde), para
    // que la pieza se lea como parte del panel y no como un chip suelto.
    Rectangle {
      id: cap
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: 34
      height: 34
      radius: 17
      color: Qt.alpha(Settings.foreground, 0.09)

      // El icono ES la lectura: una batería dibujada que se llena con el tramo
      // del nivel (10 % a 10 %) y, si hay corriente, la misma batería con el
      // rayo dentro. Sustituye al glifo de tres barras, que redondeaba a bajo/
      // medio/alto y no seguía de verdad el porcentaje. Los códigos están en
      // Glyphs y salen del `cmap` de la fuente de este equipo, no de memoria.
      Text {
        anchors.centerIn: parent
        text: root.plugged || root.charging
          ? Glyphs.mdBatteryCharging[root.step]
          : Glyphs.mdBattery[root.step]
        font.family: Theme.fontSymbols
        font.pixelSize: 20
        color: root.tint
        textFormat: Text.PlainText
        Behavior on color { ColorAnimation { duration: 350; easing.type: Easing.OutCubic } }
      }
    }

    // El número: el protagonista de la fila. El color lo manda el nivel
    // (verde/acento/ámbar/rojo), el mismo que el arco de la isla.
    Text {
      id: pct
      anchors.left: cap.right
      anchors.leftMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      text: root.level + " %"
      font.pixelSize: 22
      font.weight: Font.Bold
      color: root.tint
      textFormat: Text.PlainText
      Behavior on color { ColorAnimation { duration: 350; easing.type: Easing.OutCubic } }
    }

    // Estado en texto, a la derecha y en segundo plano. Se desvanece cuando no
    // hay nada que decir (en reposo) en vez de dejar un hueco fijo.
    Text {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: root.stateText
      font.pixelSize: 12
      font.weight: Font.DemiBold
      color: Settings.muted
      textFormat: Text.PlainText
      opacity: root.stateText === "" ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: 180 } }
    }
  }

  // ── Barra de nivel: la lectura continua ───────────────────────────────────
  // Pista tenue de extremos redondeados y relleno del color del nivel. Sin
  // manija y sin zona de agarre: aquí no hay nada que arrastrar.
  Item {
    id: bar
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: head.bottom
    anchors.topMargin: 8
    height: 8

    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: Qt.alpha(Settings.foreground, 0.10)
    }

    Rectangle {
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      width: Math.max(0, parent.width * root.level / 100)
      radius: Math.min(width, height) / 2
      color: root.tint
      // El nivel salta de 1 en 1 (o de golpe al enchufar): la anchura se anima
      // para que la barra "crezca" en vez de teletransportarse.
      Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: 350; easing.type: Easing.OutCubic } }
    }
  }
}
