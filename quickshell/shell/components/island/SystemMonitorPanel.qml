import QtQuick
import QtQuick.Layouts

import qs.services

// Monitor de recursos al estilo minflair: tarjetas con icono, título, métricas
// y anillo segmentado. Al pulsar una tarjeta se abre su detalle.
Item {
    id: root
    anchors.fill: parent

    // 0 = vista general. 1 CPU · 2 RAM · 3 Disco · 4 GPU.
    property int detailView: 0

    focus: true
    Keys.onEscapePressed: (e) => {
        e.accepted = true
        if (root.detailView !== 0) root.detailView = 0
        else SystemUsage.close()
    }

    onVisibleChanged: {
        if (visible) root.forceActiveFocus()
        else root.detailView = 0
    }

    Timer {
        interval: 60
        repeat: true
        running: root.visible
        onTriggered: { if (!root.activeFocus) root.forceActiveFocus() }
    }

    // Nombres cortos para que quepan en la tarjeta ("Intel Core i7-10750H").
    function cleanCpu(n: string): string {
        if (!n) return "CPU"
        return n.replace(/\(R\)|\(TM\)/g, "").replace(/\s+CPU\s*@.*$/, "").replace(/\s+/g, " ").trim()
    }
    function cleanGpu(n: string): string {
        if (!n) return "GPU"
        return n.replace(/^NVIDIA\s+/, "").replace(/GeForce\s+/, "").replace(/\s+/g, " ").trim()
    }

    // ── Anillo segmentado (mismo trazo que minflair: 24 segmentos, arco de 270°)
    component RadialGauge: Item {
        id: gauge
        property real value: 0          // 0..100
        property real hotFrom: 80       // a partir de aquí el anillo se tiñe de alerta
        property int size: 64
        readonly property int segmentCount: 24
        readonly property int activeSegments: Math.round(Math.max(0, Math.min(100, value)) / 100 * segmentCount)
        readonly property color activeColor: value >= hotFrom ? Theme.danger : Settings.accent
        readonly property real innerRadius: size * 0.27
        readonly property real outerRadius: size * 0.5
        readonly property real segmentWidth: Math.max(2, size * 0.055)
        readonly property real midRadius: (innerRadius + outerRadius) / 2
        readonly property real segLen: outerRadius - innerRadius - 2

        width: size
        height: size
        Layout.preferredWidth: size
        Layout.preferredHeight: size

        Repeater {
            model: gauge.segmentCount
            Rectangle {
                required property int index
                readonly property real angleDeg: -225 + (index / (gauge.segmentCount - 1)) * 270
                readonly property real angleRad: angleDeg * Math.PI / 180
                width: gauge.segmentWidth
                height: gauge.segLen
                radius: width / 2
                x: gauge.size / 2 + gauge.midRadius * Math.cos(angleRad) - width / 2
                y: gauge.size / 2 + gauge.midRadius * Math.sin(angleRad) - height / 2
                rotation: angleDeg + 90
                color: index < gauge.activeSegments ? gauge.activeColor : Qt.alpha(Settings.foreground, 0.12)
                Behavior on color { ColorAnimation { duration: 150 } }
            }
        }

        Text {
            anchors.centerIn: parent
            text: Math.round(gauge.value) + "%"
            color: gauge.value >= gauge.hotFrom ? Theme.danger : Settings.foreground
            font.pixelSize: Math.max(10, gauge.size * 0.2)
            font.weight: Font.DemiBold
        }
    }

    // ── Icono en cuadro (igual que la tarjeta de minflair) ───────────────────
    component IconChip: Rectangle {
        property string glyph: ""
        property color tint: Settings.accent
        width: 24
        height: 24
        radius: 6
        color: Qt.alpha(tint, 0.14)
        Text {
            anchors.centerIn: parent
            text: glyph
            color: tint
            font.family: Theme.fontSymbols
            font.pixelSize: 13
        }
    }

    // ── Fila clave/valor ───────────────────────────────────────────────────────
    component InfoLine: RowLayout {
        property string label: ""
        property string value: ""
        spacing: 6
        Layout.fillWidth: true
        Text {
            text: label.toUpperCase()
            color: Settings.muted
            font.pixelSize: 9
            font.weight: Font.DemiBold
            Layout.preferredWidth: 58
        }
        Text {
            text: value
            color: Settings.foreground
            font.pixelSize: 11
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    // ── Tarjeta resumen: título + métricas a la izquierda, anillo a la derecha
    component MonitorCard: Rectangle {
        id: card
        property string glyph: ""
        property string title: ""
        property real value: 0
        property int index: 0
        property color tint: value >= 80 ? Theme.danger : Settings.accent
        default property alias metrics: metricsCol.data

        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 12
        color: cardArea.containsMouse ? Qt.alpha(Settings.foreground, 0.10) : Qt.alpha(Settings.foreground, 0.06)
        border.color: Qt.alpha(Settings.foreground, 0.10)
        border.width: 1
        Behavior on color { ColorAnimation { duration: 120 } }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            RowLayout {
                spacing: 6
                Layout.fillWidth: true
                IconChip { glyph: card.glyph; tint: card.tint }
                Text {
                    text: card.title
                    color: Settings.foreground
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            RowLayout {
                spacing: 8
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    id: metricsCol
                    spacing: 3
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                }

                RadialGauge {
                    value: card.value
                    size: 58
                    Layout.alignment: Qt.AlignVCenter
                }
            }
        }

        MouseArea {
            id: cardArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.detailView = card.index
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // Cabecera
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                visible: root.detailView !== 0
                width: 24; height: 24; radius: 6
                color: Qt.alpha(Settings.foreground, 0.08)
                Text { anchors.centerIn: parent; text: "←"; color: Settings.foreground; font.pixelSize: 14 }
                MouseArea { anchors.fill: parent; onClicked: root.detailView = 0 }
            }

            Text {
                text: ["Sistema", "CPU", "Memoria", "Disco", "GPU"][root.detailView]
                color: Settings.foreground
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: root.detailView === 0
                text: "↑ " + Math.floor(SystemUsage.uptime / 3600) + "h " + Math.floor((SystemUsage.uptime % 3600) / 60) + "m"
                color: Settings.muted
                font.pixelSize: 10
            }
        }

        // ── Vista general: 2×2 tarjetas ───────────────────────────────────
        GridLayout {
            visible: root.detailView === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 2
            rowSpacing: 8
            columnSpacing: 8

            MonitorCard {
                index: 1
                glyph: "\uf2db"
                title: root.cleanCpu(SystemUsage.cpuModel)
                value: SystemUsage.cpu
                InfoLine { label: "temp"; value: SystemUsage.cpuTemp.toFixed(0) + "°C" }
                InfoLine { label: "freq"; value: SystemUsage.cpuFreq + " MHz" }
            }
            MonitorCard {
                index: 2
                glyph: "\ue266"
                title: "Memoria"
                value: SystemUsage.ramPct
                InfoLine { label: "usado"; value: (SystemUsage.ramUsed / 1048576).toFixed(1) + " GiB" }
                InfoLine { label: "total"; value: (SystemUsage.ramTotal / 1048576).toFixed(1) + " GiB" }
            }
            MonitorCard {
                index: 3
                glyph: "\uf0a0"
                title: SystemUsage.diskName !== "" ? SystemUsage.diskName : "Disco"
                value: SystemUsage.diskPct
                InfoLine { label: "usado"; value: (SystemUsage.diskUsed / 1073741824).toFixed(1) + " GiB" }
                InfoLine { label: "total"; value: (SystemUsage.diskTotal / 1073741824).toFixed(1) + " GiB" }
            }
            MonitorCard {
                index: 4
                glyph: "\uf05b"
                title: SystemUsage.gpuName !== "" ? root.cleanGpu(SystemUsage.gpuName) : "GPU"
                value: SystemUsage.gpuUsage
                visible: SystemUsage.gpuName !== ""
                InfoLine { label: "temp"; value: SystemUsage.gpuTemp.toFixed(0) + "°C" }
                InfoLine { label: "vram"; value: SystemUsage.gpuVramUsed.toFixed(0) + " / " + SystemUsage.gpuVramTotal.toFixed(0) + " MiB" }
            }
        }

        // ── Detalle: anillo grande + todos los datos ──────────────────────
        RowLayout {
            visible: root.detailView !== 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            RadialGauge {
                value: root.detailView === 1 ? SystemUsage.cpu
                     : root.detailView === 2 ? SystemUsage.ramPct
                     : root.detailView === 3 ? SystemUsage.diskPct
                     : SystemUsage.gpuUsage
                size: 104
                Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                InfoLine { visible: root.detailView === 1; label: "modelo"; value: root.cleanCpu(SystemUsage.cpuModel) }
                InfoLine { visible: root.detailView === 1; label: "temp"; value: SystemUsage.cpuTemp.toFixed(0) + "°C" }
                InfoLine { visible: root.detailView === 1; label: "freq"; value: SystemUsage.cpuFreq + " MHz" }
                InfoLine { visible: root.detailView === 1; label: "núcleos"; value: SystemUsage.cpuCores + "" }
                InfoLine { visible: root.detailView === 1; label: "carga"; value: SystemUsage.loadAvg.toFixed(2) }

                InfoLine { visible: root.detailView === 2; label: "usado"; value: (SystemUsage.ramUsed / 1048576).toFixed(2) + " GiB" }
                InfoLine { visible: root.detailView === 2; label: "total"; value: (SystemUsage.ramTotal / 1048576).toFixed(2) + " GiB" }
                InfoLine { visible: root.detailView === 2; label: "libre"; value: ((SystemUsage.ramTotal - SystemUsage.ramUsed) / 1048576).toFixed(2) + " GiB" }

                InfoLine { visible: root.detailView === 3; label: "montaje"; value: SystemUsage.diskName !== "" ? SystemUsage.diskName : "/" }
                InfoLine { visible: root.detailView === 3; label: "usado"; value: (SystemUsage.diskUsed / 1073741824).toFixed(2) + " GiB" }
                InfoLine { visible: root.detailView === 3; label: "total"; value: (SystemUsage.diskTotal / 1073741824).toFixed(2) + " GiB" }
                InfoLine { visible: root.detailView === 3; label: "libre"; value: ((SystemUsage.diskTotal - SystemUsage.diskUsed) / 1073741824).toFixed(2) + " GiB" }

                InfoLine { visible: root.detailView === 4; label: "modelo"; value: root.cleanGpu(SystemUsage.gpuName) }
                InfoLine { visible: root.detailView === 4; label: "temp"; value: SystemUsage.gpuTemp.toFixed(0) + "°C" }
                InfoLine { visible: root.detailView === 4; label: "vram"; value: SystemUsage.gpuVramUsed.toFixed(0) + " / " + SystemUsage.gpuVramTotal.toFixed(0) + " MiB" }
            }
        }
    }
}
