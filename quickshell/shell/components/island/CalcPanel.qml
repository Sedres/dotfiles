import QtQuick
import QtQuick.Layouts

import qs.services

// Panel de la calculadora: vive en el pill central (estado "calc" de Island.qml),
// igual que EmojiPanel/ClipboardPanel: morph en el sitio, contenido que rellena.
// Display de dos líneas (cuenta en pequeño + entrada/resultado en grande) y
// teclado 4×5 con jerarquía número/operador/acción.
//  - Teclado físico: dígitos, ".", "+-*/", Enter (=), Retroceso, Supr (AC), Escape.
//  - Clic en el hueco del panel cierra sin borrar (igual que EmojiPanel).
Item {
  id: root

  readonly property bool opened: Calculator.menuActive
  readonly property int pad: 20

  // ── Apertura: foco para el teclado físico ────────────────────────────────
  // Patrón de RecordPanel/PowerMenu: foco + guard porque la (re)activación de
  // la ventana al conceder el teclado (IslandWindow, Exclusive) pisa el foco.
  focus: root.opened
  onVisibleChanged: { if (root.visible) root.forceActiveFocus() }
  Timer {
    interval: 60
    repeat: true
    running: root.opened && root.visible
    onTriggered: { if (root.opened && root.visible && !root.activeFocus) root.forceActiveFocus() }
  }

  // Clic en el hueco del panel (fuera de piezas): cierra sin borrar.
  MouseArea {
    anchors.fill: parent
    onClicked: Calculator.close()
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.pad
    spacing: 12

    // ── Display ────────────────────────────────────────────────────────
    Rectangle {
      id: displayBg
      Layout.fillWidth: true
      Layout.preferredHeight: 96
      radius: 18
      color: Qt.alpha(Settings.foreground, 0.06)
      border.color: Theme.silhouette(Settings.foreground)
      border.width: 1

      // Traga los clics sobre el display para que no cierren el panel.
      MouseArea { anchors.fill: parent }

      Column {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 2

        // La cuenta que dio el resultado ("2+3 ="), solo tras evaluar.
        Text {
          width: parent.width
          height: 18
          visible: Calculator.lastExpr !== ""
          horizontalAlignment: Text.AlignRight
          verticalAlignment: Text.AlignVCenter
          font.pixelSize: 13
          elide: Text.ElideLeft
          color: Settings.muted
          text: Calculator.lastExpr
        }

        // Entrada en curso o resultado, en grande.
        Text {
          width: parent.width
          height: Calculator.lastExpr !== "" ? parent.height - 20 : parent.height
          horizontalAlignment: Text.AlignRight
          verticalAlignment: Text.AlignVCenter
          font.pixelSize: 32
          font.weight: Font.DemiBold
          elide: Text.ElideLeft
          color: Calculator.expr === "Error" ? Theme.danger : Settings.foreground
          text: Calculator.expr
        }
      }
    }

    // ── Teclado ────────────────────────────────────────────────────────
    GridLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      columns: 4
      rowSpacing: 8
      columnSpacing: 8

      CalcKey {
        text: "AC"; accent: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.clear()
      }
      CalcKey {
        text: "⌫"; accent: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.backspace()
      }
      CalcKey {
        text: "÷"; op: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendOp("/")
      }
      CalcKey {
        text: "×"; op: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendOp("*")
      }

      CalcKey {
        text: "7"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("7")
      }
      CalcKey {
        text: "8"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("8")
      }
      CalcKey {
        text: "9"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("9")
      }
      CalcKey {
        text: "−"; op: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendOp("-")
      }

      CalcKey {
        text: "4"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("4")
      }
      CalcKey {
        text: "5"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("5")
      }
      CalcKey {
        text: "6"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("6")
      }
      CalcKey {
        text: "+"; op: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendOp("+")
      }

      CalcKey {
        text: "1"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("1")
      }
      CalcKey {
        text: "2"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("2")
      }
      CalcKey {
        text: "3"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit("3")
      }
      CalcKey {
        text: "="; equals: true
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.rowSpan: 2
        onPressed: Calculator.equals()
      }

      CalcKey {
        text: "0"; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.columnSpan: 2
        onPressed: Calculator.appendDigit("0")
      }
      CalcKey {
        text: "."; num: true
        Layout.fillWidth: true; Layout.fillHeight: true
        onPressed: Calculator.appendDigit(".")
      }
    }
  }

  // ── Teclado físico ─────────────────────────────────────────────────────
  // Un solo `Keys.onPressed` con `e.key`/`e.text`, como ChronoPanel: los
  // handlers por tecla no existen todos en QtQuick y uno solo que falte
  // rompe el componente entero (y con él Island, o sea toda la shell).
  Keys.onPressed: (e) => {
    if (!root.opened) return
    var t = e.text
    if (t >= "0" && t <= "9") { e.accepted = true; Calculator.appendDigit(t); return }
    if (t === "." || t === ",") { e.accepted = true; Calculator.appendDigit("."); return }
    if (t === "+") { e.accepted = true; Calculator.appendOp("+"); return }
    if (t === "-") { e.accepted = true; Calculator.appendOp("-"); return }
    if (t === "*" || t === "x" || t === "X") { e.accepted = true; Calculator.appendOp("*"); return }
    if (t === "/") { e.accepted = true; Calculator.appendOp("/"); return }
    if (t === "=") { e.accepted = true; Calculator.equals(); return }
    if (e.key === Qt.Key_Enter || e.key === Qt.Key_Return) { e.accepted = true; Calculator.equals() }
    else if (e.key === Qt.Key_Backspace) { e.accepted = true; Calculator.backspace() }
    else if (e.key === Qt.Key_Delete) { e.accepted = true; Calculator.clear() }
    else if (e.key === Qt.Key_Escape) { e.accepted = true; Calculator.close() }
    else if (e.key === Qt.Key_Space) { e.accepted = true; Calculator.equals() }
  }
}
