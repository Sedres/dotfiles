pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import qs.components.widgets

// Estado de los bloqueos de teclado (Caps/Num Lock) y OSD.
Singleton {
    id: root

    property bool capsLock: false
    property bool numLock: false
    property bool osdActive: false
    property string osdKind: "caps"   // "caps" | "num"
    property bool osdOn: false

    // Polling cada 200 ms: lee ambos LEDs y muestra OSD si cambia.
    Timer {
        interval: 500
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.check()
    }

    Process {
        id: ledProc
        command: ["sh", "-c", "echo \"caps=$(cat /sys/class/leds/*capslock*/brightness 2>/dev/null || echo 0) num=$(cat /sys/class/leds/*numlock*/brightness 2>/dev/null || echo 0)\""]
        stdout: SplitParser {
            onRead: (data) => {
                var m = String(data).match(/caps=(\d+)\s+num=(\d+)/)
                if (!m) return
                var caps = (m[1] === "1")
                var num = (m[2] === "1")
                var changedCaps = (caps !== root.capsLock)
                var changedNum = (num !== root.numLock)
                if (changedCaps || changedNum) {
                    root.capsLock = caps
                    root.numLock = num
                    if (changedCaps) { root.osdKind = "caps"; root.osdOn = caps }
                    else { root.osdKind = "num"; root.osdOn = num }
                    root.showOsd()
                }
            }
        }
    }

    function check(): void {
        if (!ledProc.running) ledProc.running = true
    }

    function showOsd(): void {
        // En la barra extendida el OSD es un toast: no cierra el panel ni el
        // modal abiertos, solo sustituye al aviso anterior. En la isla se
        // mantiene el «lo último gana» de siempre.
        if (Settings.shellStyle === "extended") Surfaces.dismissToasts()
        else Surfaces.supersede()
        root.osdActive = true
        osdHide.restart()
    }

    Delayer {
        id: osdHide
        threshold: Settings.osdDuration
        onDone: root.osdActive = false
    }
}