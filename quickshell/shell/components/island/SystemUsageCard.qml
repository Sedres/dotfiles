import QtQuick
import QtQuick.Layouts

import qs.services

// Tarjeta de uso del sistema estilo minflair: icono + título + anillo segmentado
// con el porcentaje en el centro, y métricas debajo.
Rectangle {
    id: root

    property string icon: ""
    property string title: ""
    property int usage: 0
    property color accentColor: Settings.accent
    property int hotUsageThreshold: 60
    default property alias content: detailsContainer.data

    radius: 12
    color: Qt.alpha(Settings.foreground, 0.06)
    border.color: Qt.alpha(Settings.foreground, 0.10)
    border.width: 1

    RowLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // Izquierda: icono + título + métricas
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            RowLayout {
                spacing: 8
                Layout.fillWidth: true

                Rectangle {
                    width: 28
                    height: 28
                    radius: 6
                    color: Theme.bgAccent !== undefined ? Theme.bgAccent : Qt.alpha(root.accentColor, 0.15)

                    Text {
                        anchors.centerIn: parent
                        text: root.icon
                        color: root.accentColor
                        font.family: Theme.fontSymbols
                        font.pixelSize: 16
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.title
                    color: Settings.foreground
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            ColumnLayout {
                id: detailsContainer
                Layout.fillWidth: true
                spacing: 2
            }

            Item { Layout.fillHeight: true }
        }

        // Derecha: anillo segmentado
        Item {
            id: radial

            readonly property int size: 72
            readonly property int segmentCount: 20
            readonly property int activeSegments: Math.round((Math.max(0, Math.min(100, root.usage)) / 100) * segmentCount)
            readonly property real innerRadius: size * 0.30
            readonly property real outerRadius: size * 0.46
            readonly property real segmentWidth: 3
            readonly property real startAngle: -225
            readonly property real sweepAngle: 270
            readonly property real midRadius: (innerRadius + outerRadius) / 2
            readonly property real segLen: outerRadius - innerRadius - 2

            width: size
            height: size
            Layout.preferredWidth: size
            Layout.preferredHeight: size
            Layout.alignment: Qt.AlignVCenter | Qt.AlignRight

            Repeater {
                model: radial.segmentCount

                Rectangle {
                    id: seg
                    readonly property real fraction: index / (radial.segmentCount - 1)
                    readonly property real angleDeg: radial.startAngle + fraction * radial.sweepAngle
                    readonly property real angleRad: angleDeg * Math.PI / 180
                    readonly property bool active: index < radial.activeSegments
                    property real lit: active ? 1 : 0

                    width: radial.segmentWidth
                    height: radial.segLen
                    radius: radial.segmentWidth / 2
                    x: radial.size / 2 + radial.midRadius * Math.cos(angleRad) - width / 2
                    y: radial.size / 2 + radial.midRadius * Math.sin(angleRad) - height / 2
                    rotation: angleDeg + 90
                    color: active ? root.accentColor : Qt.alpha(Settings.foreground, 0.12)
                }
            }

            Text {
                anchors.centerIn: parent
                text: root.usage + "%"
                color: root.accentColor
                font.pixelSize: 13
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}