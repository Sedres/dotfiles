import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

// =============================================================================
// MSI Keyboard RGB — control de msi-perkeyrgb para GL65 / SteelSeries KLC.
// Arrancar con: qs -c msi-kb
// =============================================================================
ShellRoot {
  id: root

  FloatingWindow {
    id: win
    visible: true
    title: "MSI Keyboard RGB"
    color: "transparent"

    implicitWidth: 440
    implicitHeight: 640
    minimumSize: Qt.size(380, 560)

    // ── Ejecuta msi-perkeyrgb con los argumentos dados ──────────────────────
    function runCmd(args: var): void {
      status.text = "Aplicando…"
      status.dotColor = "#f9e2af"
      proc.running = false
      Qt.callLater(function() {
        proc.command = args
        proc.running = true
      })
    }

    function validHex(s: string): bool {
      return /^[0-9a-fA-F]{6}$/.test(s)
    }

    // ── Fondo principal ─────────────────────────────────────────────────────
    Rectangle {
      anchors.fill: parent
      radius: 16
      color: "#0f0f17"
      border.color: "#2a2a3c"
      border.width: 1

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14

        // ── Cabecera ────────────────────────────────────────────────────────
        RowLayout {
          Layout.fillWidth: true
          spacing: 12

          Rectangle {
            width: 42
            height: 42
            radius: 12
            color: "#1e1e2e"
            Text {
              anchors.centerIn: parent
              text: "⌨"
              font.pixelSize: 22
              color: "#89b4fa"
            }
          }

          ColumnLayout {
            spacing: 1
            Layout.fillWidth: true
            Text {
              text: "MSI Keyboard RGB"
              color: "#cdd6f4"
              font.pixelSize: 19
              font.bold: true
            }
            Text {
              text: "GL65 Leopard · SteelSeries KLC"
              color: "#6c7086"
              font.pixelSize: 11
            }
          }

          Rectangle {
            width: 10
            height: 10
            radius: 5
            color: status.dotColor
            Layout.alignment: Qt.AlignVCenter
          }
        }

        // ── Vista previa ────────────────────────────────────────────────────
        Rectangle {
          Layout.fillWidth: true
          height: 84
          radius: 14
          color: "#181825"
          border.color: "#2a2a3c"
          border.width: 1

          Rectangle {
            anchors.centerIn: parent
            width: 56
            height: 56
            radius: 28
            color: win.validHex(colorField.text) ? ("#" + colorField.text) : "#313244"
            border.color: "#45475a"
            border.width: 2
          }

          Text {
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            text: "Color actual"
            color: "#a6adc8"
            font.pixelSize: 12
          }

          Text {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            text: "#" + (win.validHex(colorField.text) ? colorField.text : "------")
            color: "#cdd6f4"
            font.pixelSize: 16
            font.family: "monospace"
            font.bold: true
          }
        }

        // ── Colores rápidos ─────────────────────────────────────────────────
        Text {
          text: "COLORES RÁPIDOS"
          color: "#6c7086"
          font.pixelSize: 10
          font.letterSpacing: 1.5
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: 10

          Repeater {
            model: [
              { hex: "ff0000", name: "Rojo" },
              { hex: "ff8800", name: "Naranja" },
              { hex: "ffff00", name: "Amarillo" },
              { hex: "00ff00", name: "Verde" },
              { hex: "00ffff", name: "Cyan" },
              { hex: "0000ff", name: "Azul" },
              { hex: "ff00ff", name: "Magenta" },
              { hex: "ffffff", name: "Blanco" }
            ]

            Rectangle {
              width: 34
              height: 34
              radius: 17
              color: "#" + modelData.hex
              border.color: colorField.text.toLowerCase() === modelData.hex ? "#cdd6f4" : "#313244"
              border.width: colorField.text.toLowerCase() === modelData.hex ? 3 : 1
              Layout.alignment: Qt.AlignHCenter

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  colorField.text = modelData.hex
                  win.runCmd(["msi-perkeyrgb", "-m", "GL63", "-s", modelData.hex])
                }
              }
            }
          }
        }

        // ── Color personalizado ─────────────────────────────────────────────
        Rectangle {
          Layout.fillWidth: true
          radius: 14
          color: "#181825"
          border.color: "#2a2a3c"
          border.width: 1
          implicitHeight: customCol.implicitHeight + 24

          ColumnLayout {
            id: customCol
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            RowLayout {
              Layout.fillWidth: true
              spacing: 8

              TextField {
                id: colorField
                Layout.fillWidth: true
                text: "ff0000"
                placeholderText: "RRGGBB (sin #)"
                color: "#cdd6f4"
                font.family: "monospace"
                font.pixelSize: 14
                background: Rectangle {
                  color: "#11111b"
                  radius: 8
                  border.color: "#313244"
                  border.width: 1
                }
              }

              Button {
                text: "🎨 Elegir"
                onClicked: colorDialog.open()
                background: Rectangle {
                  color: parent.hovered ? "#313244" : "#1e1e2e"
                  radius: 8
                  border.color: "#45475a"
                  border.width: 1
                }
                contentItem: Text {
                  text: parent.text
                  color: "#cdd6f4"
                  font.pixelSize: 12
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  padding: 8
                }
              }
            }

            Button {
              text: "Aplicar color personalizado"
              Layout.fillWidth: true
              enabled: win.validHex(colorField.text)
              onClicked: win.runCmd(["msi-perkeyrgb", "-m", "GL63", "-s", colorField.text])
              background: Rectangle {
                color: parent.enabled ? (parent.hovered ? "#74c7ec" : "#89b4fa") : "#313244"
                radius: 8
              }
              contentItem: Text {
                text: parent.text
                color: "#11111b"
                font.pixelSize: 13
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                padding: 10
              }
            }
          }
        }

        // ── Presets ─────────────────────────────────────────────────────────
        Text {
          text: "PRESETS"
          color: "#6c7086"
          font.pixelSize: 10
          font.letterSpacing: 1.5
        }

        GridLayout {
          Layout.fillWidth: true
          columns: 2
          rowSpacing: 6
          columnSpacing: 6

          Repeater {
            model: ["aqua", "chakra", "default", "disco",
                    "drain", "freeway", "rainbow-split", "roulette"]

            Button {
              text: modelData
              Layout.fillWidth: true
              onClicked: win.runCmd(["msi-perkeyrgb", "-m", "GL63", "-p", modelData])
              background: Rectangle {
                color: parent.hovered ? "#313244" : "#181825"
                radius: 8
                border.color: "#2a2a3c"
                border.width: 1
              }
              contentItem: Text {
                text: parent.text
                color: "#cdd6f4"
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                padding: 8
              }
            }
          }
        }

        Item { Layout.fillHeight: true }

        // ── Pie ─────────────────────────────────────────────────────────────
        RowLayout {
          Layout.fillWidth: true
          spacing: 8

          Button {
            text: "Apagar"
            Layout.fillWidth: true
            onClicked: win.runCmd(["msi-perkeyrgb", "-m", "GL63", "--disable"])
            background: Rectangle {
              color: parent.hovered ? "#3a1e2a" : "#1e1e2e"
              radius: 8
              border.color: "#45273a"
              border.width: 1
            }
            contentItem: Text {
              text: parent.text
              color: "#f38ba8"
              font.pixelSize: 12
              font.bold: true
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              padding: 9
            }
          }

          Button {
            text: "Probar"
            Layout.fillWidth: true
            onClicked: win.runCmd(["msi-perkeyrgb", "--version"])
            background: Rectangle {
              color: parent.hovered ? "#313244" : "#1e1e2e"
              radius: 8
              border.color: "#45475a"
              border.width: 1
            }
            contentItem: Text {
              text: parent.text
              color: "#a6adc8"
              font.pixelSize: 12
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              padding: 9
            }
          }
        }

        // ── Estado ──────────────────────────────────────────────────────────
        Rectangle {
          Layout.fillWidth: true
          height: 34
          radius: 8
          color: "#181825"

          RowLayout {
            anchors.centerIn: parent
            spacing: 8
            Rectangle {
              width: 8
              height: 8
              radius: 4
              color: status.dotColor
            }
            Text {
              id: status
              property string dotColor: "#a6e3a1"
              text: "Listo"
              color: "#a6adc8"
              font.pixelSize: 11
            }
          }
        }
      }
    }

    ColorDialog {
      id: colorDialog
      title: "Elige un color"
      onAccepted: {
        var c = selectedColor.toString()
        colorField.text = c.substring(1, 7).toLowerCase()
      }
    }

    Process {
      id: proc
      running: false
      onExited: (code, statusCode) => {
        if (code === 0) {
          status.text = "Aplicado correctamente"
          status.dotColor = "#a6e3a1"
        } else {
          status.text = "Error (código " + code + ")"
          status.dotColor = "#f38ba8"
        }
      }
    }

  }
}
