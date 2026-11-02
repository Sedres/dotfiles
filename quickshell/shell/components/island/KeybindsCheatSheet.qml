import QtQuick
import QtQuick.Layouts

import qs.services

// Hoja de atajos (Super+K): lista los atajos más usados de la shell y de niri.
Item {
    id: root
    anchors.fill: parent

    focus: true
    Keys.onEscapePressed: (e) => { e.accepted = true; Keybinds.close() }

    onVisibleChanged: {
        if (visible) root.forceActiveFocus()
    }

    Timer {
        interval: 60
        repeat: true
        running: root.visible
        onTriggered: { if (!root.activeFocus) root.forceActiveFocus() }
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 16
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col
            width: parent.width
            spacing: 12

            Text {
                text: "Atajos de teclado"
                color: Settings.foreground
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }

            // Sección helper
            component Section: ColumnLayout {
                property string title: ""
                spacing: 4
                Text {
                    text: title
                    color: Settings.accent
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
            }

            component Row: RowLayout {
                property string key: ""
                property string desc: ""
                spacing: 12
                Layout.fillWidth: true
                Rectangle {
                    width: 140
                    height: 24
                    radius: 6
                    color: Qt.alpha(Settings.foreground, 0.08)
                    Text {
                        anchors.centerIn: parent
                        text: key
                        color: Settings.foreground
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.family: "monospace"
                    }
                }
                Text {
                    text: desc
                    color: Settings.muted
                    font.pixelSize: 11
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }

            Section { title: "Shell" }
            Row { key: "Super+K"; desc: "Esta hoja de atajos" }
            Row { key: "Mod+Space"; desc: "Lanzador de aplicaciones" }
            Row { key: "Mod+P"; desc: "Panel rápido (ajustes)" }
            Row { key: "Mod+Comma"; desc: "Panel de configuración" }
            Row { key: "Mod+Shift+Q"; desc: "Menú de energía" }
            Row { key: "Mod+Shift+W"; desc: "Selector de fondos" }
            Row { key: "Mod+Shift+T"; desc: "Temporizador" }
            Row { key: "Mod+Shift+R"; desc: "Grabador de pantalla" }
            Row { key: "Mod+Shift+C"; desc: "Calculadora" }
            Row { key: "Mod+Shift+Esc"; desc: "Monitor de recursos" }
            Row { key: "Mod+V"; desc: "Portapapeles" }
            Row { key: "Mod+Period"; desc: "Selector de emoji" }
            Row { key: "Mod+M"; desc: "Reproductor de medios" }
            Row { key: "Mod+L"; desc: "Bloquear pantalla" }

            Section { title: "Ventanas y workspaces" }
            Row { key: "Mod+T"; desc: "Abrir terminal" }
            Row { key: "Mod+W"; desc: "Abrir navegador" }
            Row { key: "Mod+E"; desc: "Explorador de archivos" }
            Row { key: "Mod+Q"; desc: "Cerrar ventana" }
            Row { key: "Mod+F"; desc: "Maximizar columna" }
            Row { key: "Mod+Shift+F"; desc: "Pantalla completa" }
            Row { key: "Mod+H/J/K/L"; desc: "Mover foco" }
            Row { key: "Mod+Shift+H/J/K/L"; desc: "Mover ventana" }
            Row { key: "Mod+U/I"; desc: "Workspace anterior/siguiente" }
            Row { key: "Mod+Shift+U/I"; desc: "Mover workspace" }

            Section { title: "Captura" }
            Row { key: "Mod+Shift+S"; desc: "Menú de captura" }
            Row { key: "Print"; desc: "Captura de pantalla" }

            Section { title: "Sistema" }
            Row { key: "Mod+Shift+E"; desc: "Cerrar sesión" }
            Row { key: "Mod+Shift+P"; desc: "Apagar pantallas" }
            Row { key: "Ctrl+Alt+Delete"; desc: "Cerrar sesión (confirmación)" }
        }
    }
}