pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import qs.components.widgets
import qs.services

// Monitor de uso del sistema: CPU, RAM y disco raíz.
Singleton {
  id: root

  property bool menuActive: false
  readonly property bool isOpen: menuActive

  property real cpu: 0
  property real cpuTemp: 0
  property real cpuFreq: 0
  property int cpuCores: 1
  property string cpuModel: "CPU"

  property real ramUsed: 0
  property real ramTotal: 1

  property real diskUsed: 0
  property real diskTotal: 1
  property string diskName: ""

  property string gpuName: ""
  property real gpuTemp: 0
  property real gpuUsage: 0
  property real gpuVramUsed: 0
  property real gpuVramTotal: 1

  property real loadAvg: 0
  property real uptime: 0

  readonly property real ramPct: root.ramTotal > 0 ? (root.ramUsed / root.ramTotal * 100) : 0
  readonly property real diskPct: root.diskTotal > 0 ? (root.diskUsed / root.diskTotal * 100) : 0

  property bool ready: false

  function open(): void {
    Surfaces.open("system")
    root.menuActive = true
  }

  function close(): void {
    root.menuActive = false
  }

  function toggle(): void {
    if (root.menuActive) root.close()
    else root.open()
  }

  Timer {
    interval: PowerProfile.saving ? 15000 : 5000
    repeat: true
    running: root.isOpen
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: proc
    command: [Quickshell.env("HOME") + "/.config/quickshell/shell/scripts/system_usage.sh"]
    stdout: SplitParser {
      onRead: (data) => root._parse(data)
    }
    onExited: (code, status) => { root.ready = (root.diskTotal > 0) }
  }

  function refresh(): void {
    if (proc.running) return
    proc.running = true
  }

  function _parse(line: string): void {
    var parts = String(line).trim().split(/\s+/)
    if (parts.length < 2) return
    if (parts[0] === "CPU") root.cpu = parseFloat(parts[1])
    else if (parts[0] === "CPU_TEMP") root.cpuTemp = parseFloat(parts[1])
    else if (parts[0] === "CPU_FREQ") root.cpuFreq = parseFloat(parts[1])
    else if (parts[0] === "CPU_CORES") root.cpuCores = parseInt(parts[1])
    else if (parts[0] === "CPU_MODEL") root.cpuModel = parts.slice(1).join(" ")
    else if (parts[0] === "RAM_USED") root.ramUsed = parseFloat(parts[1])
    else if (parts[0] === "RAM_TOTAL") root.ramTotal = parseFloat(parts[1])
    else if (parts[0] === "DISK_USED") root.diskUsed = parseFloat(parts[1])
    else if (parts[0] === "DISK_TOTAL") root.diskTotal = parseFloat(parts[1])
    else if (parts[0] === "DISK_NAME") root.diskName = parts.slice(1).join(" ")
    else if (parts[0] === "GPU_NAME") root.gpuName = parts.slice(1).join(" ")
    else if (parts[0] === "GPU_TEMP") root.gpuTemp = parseFloat(parts[1])
    else if (parts[0] === "GPU_USAGE") root.gpuUsage = parseFloat(parts[1])
    else if (parts[0] === "GPU_VRAM_USED") root.gpuVramUsed = parseFloat(parts[1])
    else if (parts[0] === "GPU_VRAM_TOTAL") root.gpuVramTotal = parseFloat(parts[1])
    else if (parts[0] === "LOAD") root.loadAvg = parseFloat(parts[1])
    else if (parts[0] === "UPTIME") root.uptime = parseFloat(parts[1])
  }
}