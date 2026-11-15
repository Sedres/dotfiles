import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.services
import "ui"

// Panel de configuración (v2). Ventana normal de niri, no overlay.
//
// Estructura: la barra lateral (apartados y secciones) a la izquierda, y a la
// derecha la cabecera y la página de la sección elegida. Los datos los sirven
// ConfigPanel, NiriConfig y ShellConfig: este archivo solo dibuja y reenvía.
//
// El IPC `panel` es el mismo que usa scripts/settings-panel.sh y los atajos, así
// que la v2 puede sustituir a la anterior sin tocar la configuración de niri.
ShellRoot {
  id: root

  property bool open: false
  property string currentSection: ""
  property bool sidebarCollapsed: false
  property string flyoutGroup: ""
  property bool changesOpen: false

  onSidebarCollapsedChanged: root.flyoutGroup = ""

  // Al entrar en una sección de red se pide su estado, igual que el panel actual.
  onCurrentSectionChanged: root.refreshNetwork()

  function refreshNetwork(): void {
    if (root.currentSection === "shell-wifi") {
      Devices.pedir("wifi")
      Devices.pedirConexiones()
    } else if (root.currentSection === "shell-bluetooth") {
      Devices.pedir("bt")
    } else if (root.currentSection === "shell-wired") {
      Devices.pedirConexiones()
    }
  }

  Component.onCompleted: {
    var g = ConfigPanel.openGroup !== "" ? ConfigPanel.openGroup : "conectividad"
    var secs = ConfigPanel.visibleSections(g)
    if (secs.length > 0) root.currentSection = secs[0].id
  }

  function sectionPicked(id: string): void {
    root.currentSection = id
    root.flyoutGroup = ""
    var sec = ConfigPanel.sectionById(id)
    if (sec) ConfigPanel.openGroup = ConfigPanel.groupOfSection(id)
  }

  // Si la sección actual deja de existir (una búsqueda que no casa), se salta a
  // la primera visible del apartado abierto, o a la del otro, para no quedar en blanco.
  Connections {
    target: ConfigPanel
    function onQueryChanged(): void {
      if (root.currentSection === "") return
      var sec = ConfigPanel.sectionById(root.currentSection)
      if (!sec) return
      if (ConfigPanel.visibleSections(ConfigPanel.groupOfSection(root.currentSection)).some(function(s) { return s.id === root.currentSection })) return
      for (var g = 0; g < ConfigPanel.groups.length; g++) {
        var secs = ConfigPanel.visibleSections(ConfigPanel.groups[g].id)
        if (secs.length > 0) { root.currentSection = secs[0].id; return }
      }
    }
  }

  FloatingWindow {
    id: win
    visible: root.open
    title: Lang.tr("head.fallback")
    color: "transparent"

    // Blur del cristal, igual que el panel actual: solo con cristal y blur puestos.
    BackgroundEffect.blurRegion: Theme.glass && Theme.glassBlur ? blurArea : null
    Region {
      id: blurArea
      x: 0
      y: 0
      width: win.width
      height: win.height
      radius: win.ownCorner
    }

    implicitWidth: 1240
    implicitHeight: 680
    minimumSize: Qt.size(880, 540)

    readonly property int ownCorner: {
      var v = Number(ConfigPanel.valueOf("windowCornerRadius"))
      if (isNaN(v) || v < 0) return 0
      return Math.min(48, Math.round(v))
    }

    Item {
      id: ui
      anchors.fill: parent
      opacity: 0
      Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
      states: State {
        name: "open"
        when: root.open
        PropertyChanges { target: ui; opacity: 1 }
      }

      Rectangle {
        id: shell
        anchors.fill: parent
        radius: win.ownCorner
        color: Theme.glass ? Theme.windowTint : Theme.background

        Rectangle {
          id: card
          anchors.fill: parent
          radius: parent.radius
          color: Theme.glass ? Theme.windowTint : Theme.background
          clip: true

          Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.color: Theme.outlineColor(Theme.outlineVariant)
            border.width: Theme.hairline
          }

          Sidebar {
            id: sidebar
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            collapsed: root.sidebarCollapsed
            currentSection: root.currentSection
            onSectionPicked: (id) => root.sectionPicked(id)
            onFlyoutRequested: (g) => root.flyoutGroup = root.flyoutGroup === g ? "" : g
            onToggleCollapsed: root.sidebarCollapsed = !root.sidebarCollapsed
            onCloseRequested: root.open = false
          }

          Item {
            id: content
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: sidebar.right
            anchors.right: parent.right

            Header {
              id: head
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              sectionId: root.currentSection
              advanced: ConfigPanel.advancedMode
              onlyModified: ConfigPanel.onlyModified
              onToggleAdvanced: ConfigPanel.advancedMode = !ConfigPanel.advancedMode
              changesOpen: root.changesOpen
              onToggleChanges: root.changesOpen = !root.changesOpen
              onClose: root.open = false
            }

            Page {
              id: page
              anchors.top: head.bottom
              anchors.bottom: parent.bottom
              anchors.left: parent.left
              anchors.right: parent.right
              sectionId: root.currentSection
            }
          }

          // Panel de cambios: a la derecha, sobre la página.
          Changes {
            id: changes
            anchors.top: parent.top
            anchors.topMargin: 120
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.margins: 16
            visible: root.changesOpen
            z: 25
            open: root.changesOpen
            onCloseRequested: root.changesOpen = false
          }

          // Clic fuera del desplegable: lo cierra y no deja pasar el clic a la página.
          Item {
            anchors.fill: parent
            anchors.leftMargin: sidebar.width
            visible: root.flyoutGroup !== ""
            z: 15
            MouseArea {
              anchors.fill: parent
              onClicked: root.flyoutGroup = ""
            }
          }

          // Secciones de un apartado con la barra plegada.
          Rectangle {
            id: flyout
            readonly property bool shown: root.sidebarCollapsed && root.flyoutGroup !== ""
            visible: shown
            x: sidebar.width + 8
            y: Math.max(8, Math.min(sidebar.groupY(root.flyoutGroup), card.height - height - 8))
            z: 20
            width: 248
            height: flyCol.implicitHeight + 24
            radius: Theme.radiusL
            color: Theme.panelFill
            border.color: Theme.outlineColor(Theme.outlineVariant)
            border.width: Theme.hairline

            Rectangle {
              anchors.fill: parent
              radius: parent.radius
              color: Theme.surface(Theme.sHigh)
            }

            MouseArea { anchors.fill: parent }

            Column {
              id: flyCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: 12
              spacing: 4

              Text {
                leftPadding: 8
                width: parent.width
                text: ConfigPanel.groupById(root.flyoutGroup) ? String(ConfigPanel.groupById(root.flyoutGroup).title) : ""
                textFormat: Text.PlainText
                color: Qt.alpha(Theme.muted, 0.9)
                font.pixelSize: Theme.tLabelM
                font.weight: Font.DemiBold
                elide: Text.ElideRight
              }

              Repeater {
                model: flyout.shown ? ConfigPanel.visibleSections(root.flyoutGroup) : []

                delegate: Rectangle {
                  id: flyRow
                  required property var modelData
                  readonly property bool active: modelData.id === root.currentSection
                  width: flyCol.width
                  height: 40
                  radius: height / 2
                  color: active ? Theme.accentSoft
                       : (flyArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent")

                  Icon {
                    id: flyIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    kind: String(flyRow.modelData.icon)
                    size: 18
                    color: flyRow.active ? Theme.accent : Qt.alpha(Theme.muted, 0.95)
                  }

                  Text {
                    anchors.left: flyIcon.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(flyRow.modelData.title)
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: flyRow.active ? Theme.accent : Qt.alpha(Theme.foreground, 0.92)
                    font.pixelSize: Theme.tBodyM
                    font.weight: flyRow.active ? Font.DemiBold : Font.Normal
                  }

                  MouseArea {
                    id: flyArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.sectionPicked(String(flyRow.modelData.id))
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  // ── IPC `panel`: el mismo contrato que usan scripts/settings-panel.sh y los atajos ─
  IpcHandler {
    target: "panel"

    function ping(): string { return "ok" }
    function toggle(): string { root.open = !root.open; return root.open ? "abierto" : "cerrado" }
    function openPanel(): string { root.open = true; return "abierto" }
    function closePanel(): string { root.open = false; return "cerrado" }

    function changes(): string { root.changesOpen = !root.changesOpen; return "ok" }
    function undo(): string { return ConfigPanel.undo() ? "ok" : "empty" }
    function redo(): string { return ConfigPanel.redo() ? "ok" : "empty" }

    function profileSave(name: string): string { Profiles.save(name); return "ok" }
    function profileApply(name: string): string { Profiles.apply(name); return "ok" }
    function profileRemove(name: string): string { Profiles.remove(name); return "ok" }
    function profileList(): string { return Profiles.list.join(",") }

    function reload(): string {
      ConfigPanel.reloadAll()
      ConfigPanel._snapped = false
      ConfigPanel.snapshotIfEmpty()
      return "ok"
    }

    function section(id: string): string {
      var sec = ConfigPanel.sectionById(String(id || ""))
      if (!sec) return "no existe: " + id
      // Una sección avanzada no se ve sin el modo avanzado: se enciende para esta sesión.
      if (ConfigPanel.advancedSections.indexOf(sec.id) >= 0) ConfigPanel.advancedMode = true
      root.currentSection = sec.id
      ConfigPanel.openGroup = ConfigPanel.groupOfSection(sec.id)
      return "ok · " + ConfigPanel.openGroup
    }

    function sidebar(action: string): string {
      if (action === "collapse") root.sidebarCollapsed = true
      else if (action === "expand") root.sidebarCollapsed = false
      else root.sidebarCollapsed = !root.sidebarCollapsed
      return root.sidebarCollapsed ? "plegada" : "desplegada"
    }

    function flyout(groupId: string): string {
      root.flyoutGroup = String(groupId || "")
      return root.flyoutGroup === "" ? "cerrado" : root.flyoutGroup
    }

    function setValue(id: string, value: string): void {
      ConfigPanel.setValue(String(id), String(value))
    }

    function setCoupled(id: string, value: string): string {
      ConfigPanel.setCoupled(String(id), Number(value))
      return String(ConfigPanel.valueOf(String(id)))
    }

    function link(groupId: string): string {
      ConfigPanel.toggleLink(String(groupId))
      return ConfigPanel.isLinked(String(groupId)) ? "on" : "off"
    }

    function action(id: string): string {
      // Las de la tabla y las vivas («wifi:…», «bt:…», «cable:…», «net:…», «forget:…», «nf:…»).
      var vivo = String(id).indexOf(":") > 0
        && ["wifi", "bt", "cable", "net", "forget", "nf"].indexOf(String(id).slice(0, String(id).indexOf(":"))) >= 0
      if (!(id in ConfigPanel.actions) && !vivo) return "no existe la acción " + id
      ConfigPanel.runAction(String(id))
      return ConfigPanel.actionAviso
    }

    function pick(id: string): string {
      var d = ConfigPanel.defById(String(id))
      if (!d) return "no existe: " + id
      if (d.picker === undefined) return id + " no lleva selector"
      var v = String(ConfigPanel.valueOf(String(id)) || "")
      if (d.picker === "dir") Picker.pickDir(String(id), d.label, v)
      else Picker.pickFile(String(id), d.label, v)
      return "lanzado"
    }

    function pickBusy(): string { return Picker.busy ? "abierto" : "cerrado" }

    function onlyModified(on: string): string {
      ConfigPanel.onlyModified = (on === "true" || on === "1" || on === "on")
      return String(ConfigPanel.visibleDefs(root.currentSection).length)
    }

    function get(id: string): string { return String(ConfigPanel.valueOf(String(id))) }

    function restore(section: string): string {
      if (section !== "") { ConfigPanel.restoreSection(section); return "ok" }
      ConfigPanel.restoreAll()
      return "ok"
    }

    function layout(): string {
      var gs = ConfigPanel.clustersOf(root.currentSection)
      var out = []
      for (var i = 0; i < gs.length; i++)
        out.push(gs[i].id + "(" + gs[i].members.length
          + (gs[i].slider ? ",slider" : "") + (gs[i].link ? ",link" : "") + ")")
      return out.join(" ") + " | sueltos=" + ConfigPanel.looseOf(root.currentSection).length
    }

    function nav(): string {
      var out = []
      for (var i = 0; i < ConfigPanel.groups.length; i++) {
        var secs = ConfigPanel.visibleSections(ConfigPanel.groups[i].id)
        var ids = []
        for (var k = 0; k < secs.length; k++) ids.push(secs[k].id)
        out.push(ConfigPanel.groups[i].id + "(" + ids.join(",") + ")")
      }
      return out.join(" ")
    }

    function themes(): string {
      return Catalogos.temas.join(" ") + " | " + Catalogos.temasRotulos.join(" / ")
    }

    function search(q: string): string {
      ConfigPanel.query = String(q)
      var out = []
      for (var g = 0; g < ConfigPanel.groups.length; g++) {
        var secs = ConfigPanel.visibleSections(ConfigPanel.groups[g].id)
        for (var i = 0; i < secs.length; i++)
          out.push(secs[i].title + "(" + ConfigPanel.searchCount(secs[i].id) + ")")
      }
      return out.length === 0 ? "sin resultados" : out.join(", ")
    }

    function state(): string {
      return "ready=" + ConfigPanel.ready + " group=" + ConfigPanel.openGroup
        + " section=" + root.currentSection
        + " modificados=" + ConfigPanel.modifiedTotal()
        + " accion=" + ConfigPanel.actionFila
        + " paleta=" + ConfigPanel.actionAviso
        + " h=" + Math.round(win.height) + " w=" + Math.round(win.width)
    }
  }
}
