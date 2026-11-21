import QtQuick
import qs.services

// Editor de atajos de niri (keybinds.kdl), agrupados por categoría. Se puede
// añadir, editar y borrar un atajo. Las banderas (repetir, bloqueo, enfriamiento…)
// se conservan tal cual al editar: esta vista no las cambia todavía.
Column {
  id: root

  property string sectionId: ""
  visible: root.sectionId === "shell-binds"
  width: parent ? parent.width : 0
  spacing: Theme.cardGap

  property int editLine: -1
  property string adding: ""
  property string dKey: ""
  property string dCmd: ""
  property string dArgs: ""
  property string dCat: ""
  // "niri" (una acción de niri), "spawn" (un programa) o "spawn-sh" (shell).
  property string dKind: "niri"
  property string dErr: ""
  // Borrar pide confirmación: el primer clic lo arma y el segundo lo hace.
  property int armedLine: -1

  // Las acciones de niri que se ofrecen en el desplegable (nombres de
  // `niri msg action --help`). Si un atajo usa una que no está aquí, se añade
  // al desplegable al editarlo, para no perderla.
  readonly property var niriActions: [
    "focus-column-left", "focus-column-right", "focus-column-first", "focus-column-last",
    "focus-window-up", "focus-window-down", "focus-window-previous",
    "focus-workspace-up", "focus-workspace-down", "focus-workspace",
    "focus-monitor-left", "focus-monitor-right",
    "move-column-left", "move-column-right", "move-window-up", "move-window-down",
    "move-column-to-workspace-up", "move-column-to-workspace-down", "move-column-to-workspace",
    "move-window-to-workspace", "move-column-to-monitor-left", "move-column-to-monitor-right",
    "consume-window-into-column", "expel-window-from-column",
    "center-column", "center-window", "toggle-column-tabbed-display",
    "switch-preset-column-width", "maximize-column", "expand-column-to-available-width",
    "set-column-width", "set-window-height", "reset-window-height",
    "fullscreen-window", "toggle-windowed-fullscreen", "toggle-window-floating",
    "close-window", "toggle-overview", "show-hotkey-overlay",
    "screenshot", "screenshot-screen", "screenshot-window",
    "toggle-keyboard-shortcuts-inhibit", "power-off-monitors"
  ]

  function actionOptions(): var {
    var out = root.niriActions.slice()
    if (root.dCmd !== "" && out.indexOf(root.dCmd) < 0) out.push(root.dCmd)
    return out
  }

  function kindOptions(): var {
    return ["niri", "spawn", "spawn-sh"]
  }

  function kindLabels(): var {
    return [Lang.tr("binds.kind.o0"), Lang.tr("binds.kind.o1"), Lang.tr("binds.kind.o2")]
  }

  function reset(): void {
    root.editLine = -1
    root.armedLine = -1
    root.adding = ""
    root.dErr = ""
  }

  function startEdit(b): void {
    root.adding = ""
    root.editLine = b.line
    root.dKey = String(b.key || "")
    var a = (b.actions && b.actions.length > 0) ? b.actions[0] : null
    root.dCmd = a ? String(a.kind === "spawn" || a.kind === "spawn-sh" ? (a.args && a.args[0]) || "" : a.command || "") : ""
    root.dArgs = a && a.kind !== "spawn-sh" ? (a.args || []).slice(a.kind === "spawn" ? 1 : 0).join(" ") : ""
    root.dKind = a && a.kind ? String(a.kind) : "niri"
    root.dCat = String(b.category || "")
    root.dErr = ""
  }

  function startAdd(category): void {
    root.editLine = -1
    root.adding = category === "" ? " " : category
    root.dKey = ""
    root.dCmd = ""
    root.dArgs = ""
    root.dKind = "niri"
    root.dCat = category
    root.dErr = ""
  }

  function save(): void {
    var key = root.dKey.trim()
    if (key === "") { root.dErr = Lang.tr("binds.needKey"); return }
    var base = root.editLine > 0 ? null : BindsConfig.newBindTemplate()
    if (base === null) {
      for (var i = 0; i < BindsConfig.binds.length; i++)
        if (BindsConfig.binds[i].line === root.editLine) base = JSON.parse(JSON.stringify(BindsConfig.binds[i]))
    }
    if (base === null) { root.dErr = Lang.tr("binds.unreadable"); return }
    var kind = root.dKind
    if (kind === "niri" && root.dCmd.trim() === "") { root.dErr = Lang.tr("bind.needAction"); return }
    var words = root.dArgs.trim() === "" ? [] : root.dArgs.trim().split(/\s+/)
    var action
    if (kind === "spawn") action = { kind: "spawn", command: "spawn", args: [root.dCmd.trim()].concat(words) }
    else if (kind === "spawn-sh") action = { kind: "spawn-sh", command: "spawn-sh", args: [root.dCmd.trim()] }
    else action = { kind: "niri", command: root.dCmd.trim(), args: words }
    base.key = key
    base.category = root.dCat
    base.actions = [action]
    BindsConfig.saveBind(root.editLine > 0 ? root.editLine : -1, base)
    root.reset()
  }

  function actionText(b): string {
    var a = (b.actions && b.actions.length > 0) ? b.actions[0] : null
    if (!a) return Lang.tr("binds.noAction")
    if (a.kind === "spawn") return Lang.trf("binds.runs", { a: (a.args || []).join(" ") })
    if (a.kind === "spawn-sh") return Lang.trf("binds.shell", { a: (a.args && a.args[0]) || "" })
    var t = ((a.command || "") + " " + (a.args || []).join(" ")).trim()
    return t === "" ? Lang.tr("binds.noAction") : t
  }

  function flagsText(b): string {
    var f = b.flags || {}
    var out = []
    if (f.allowWhenLocked) out.push(Lang.tr("binds.flagLock"))
    if (f.repeat === false) out.push(Lang.tr("binds.flagNoRepeat"))
    if (f.allowInhibiting === false) out.push(Lang.tr("binds.flagInhibited"))
    if (f.cooldownMs !== null && f.cooldownMs !== undefined)
      out.push(Lang.trf("binds.flagCooldown", { n: f.cooldownMs }))
    return out.join(" · ")
  }

  function remove(line: int): void {
    if (root.armedLine !== line) { root.armedLine = line; return }
    root.armedLine = -1
    BindsConfig.removeBind(line)
    root.reset()
  }

  Repeater {
    model: root.visible ? BindsConfig.groups : []

    delegate: Rectangle {
      id: card
      required property var modelData
      width: root.width
      radius: Theme.radiusXxl
      color: Theme.surface(Theme.sBase)
      border.color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
      border.width: Theme.hairline
      implicitHeight: body.implicitHeight + Theme.cardPadY * 2

      readonly property string catName: String(card.modelData.category)

      Column {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.cardPadX
        anchors.topMargin: Theme.cardPadY
        spacing: 6

        Item {
          width: parent.width
          height: 40
          Text {
            anchors.left: parent.left
            anchors.right: addBtn.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: card.catName === "" ? Lang.tr("binds.noCategory") : card.catName
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Theme.foreground
            font.pixelSize: Theme.tTitleM
            font.weight: Font.DemiBold
          }
          Btn {
            id: addBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            variant: "tonal"
            text: Lang.tr("bind.add")
            onClicked: root.startAdd(card.catName)
          }
        }

        Repeater {
          model: card.modelData.binds

          delegate: Column {
            id: entry
            required property var modelData
            width: body.width
            spacing: 0

            Rectangle {
              id: bindRow
              width: parent.width
              height: 52
              radius: Theme.radiusM
              color: rowArea.containsMouse ? Theme.surface(Theme.sHigh) : "transparent"

              Rectangle {
                id: keyChip
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: 28
                width: keyTxt.implicitWidth + 20
                radius: height / 2
                color: Theme.accentSoft
                Text {
                  id: keyTxt
                  anchors.centerIn: parent
                  text: String(entry.modelData.key)
                  textFormat: Text.PlainText
                  color: Theme.accent
                  font.family: "monospace"
                  font.pixelSize: Theme.tLabelM
                  font.weight: Font.DemiBold
                }
              }

              Column {
                anchors.left: keyChip.right
                anchors.leftMargin: 14
                anchors.right: editBtn.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                  width: parent.width
                  text: root.actionText(entry.modelData)
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: Theme.foreground
                  font.pixelSize: Theme.tBodyM
                }
                Text {
                  width: parent.width
                  visible: text !== ""
                  text: root.flagsText(entry.modelData)
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: Qt.alpha(Theme.muted, 0.85)
                  font.pixelSize: Theme.tLabelM
                }
              }

              Rectangle {
                id: editBtn
                anchors.right: delBtn.left
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                radius: 18
                color: editArea.containsMouse ? Theme.surface(Theme.sHighest) : "transparent"
                Icon {
                  anchors.centerIn: parent
                  kind: "pencil-simple"
                  size: 16
                  color: Qt.alpha(Theme.foreground, 0.85)
                }
                MouseArea {
                  id: editArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.editLine === entry.modelData.line ? root.reset() : root.startEdit(entry.modelData)
                }
              }

              Rectangle {
                id: delBtn
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                radius: 18
                readonly property bool armed: root.armedLine === entry.modelData.line
                color: armed ? Theme.danger
                     : (delArea.containsMouse ? Theme.surface(Theme.sHighest) : "transparent")
                Icon {
                  anchors.centerIn: parent
                  kind: "trash-simple"
                  size: 16
                  color: parent.armed ? Theme.onAccent : Theme.danger
                }
                MouseArea {
                  id: delArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.remove(entry.modelData.line)
                }
              }

              MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
                z: -1
                onClicked: root.editLine === entry.modelData.line ? root.reset() : root.startEdit(entry.modelData)
              }
            }

            Loader {
              width: parent.width
              active: root.editLine === entry.modelData.line
              sourceComponent: editorComp
            }
          }
        }

        Loader {
          width: body.width
          active: root.adding !== "" && root.adding.trim() === card.catName.trim()
          sourceComponent: editorComp
        }
      }
    }
  }

  Component {
    id: editorComp

    Rectangle {
      width: parent ? parent.width : 0
      implicitHeight: form.implicitHeight + 24
      height: implicitHeight
      radius: Theme.radiusL
      color: Theme.surface(Theme.sHigh)

      Column {
        id: form
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 10

        Text {
          text: Lang.tr("bind.key")
          textFormat: Text.PlainText
          color: Qt.alpha(Theme.muted, 0.95)
          font.pixelSize: Theme.tLabelM
        }
        KeyCapture {
          width: parent.width
          placeholder: Lang.tr("bind.keyHint")
          value: root.dKey
          onCaptured: (v) => { root.dKey = v; root.dErr = "" }
        }

        Text {
          text: Lang.tr("bind.kind")
          textFormat: Text.PlainText
          color: Qt.alpha(Theme.muted, 0.95)
          font.pixelSize: Theme.tLabelM
        }
        Dropdown {
          width: parent.width
          options: root.kindOptions()
          labels: root.kindLabels()
          value: root.dKind
          onPicked: (v) => { root.dKind = v; root.dErr = "" }
        }

        Text {
          text: root.dKind === "niri" ? Lang.tr("bind.action") : Lang.tr("bind.cmd")
          textFormat: Text.PlainText
          color: Qt.alpha(Theme.muted, 0.95)
          font.pixelSize: Theme.tLabelM
        }
        Dropdown {
          width: parent.width
          visible: root.dKind === "niri"
          options: root.actionOptions()
          value: root.dCmd
          onPicked: (v) => root.dCmd = v
        }
        TextField {
          width: parent.width
          visible: root.dKind !== "niri"
          value: root.dCmd
          onEdited: (v) => root.dCmd = v
          onCommitted: (v) => root.dCmd = v
        }

        Text {
          text: Lang.tr("bind.args")
          textFormat: Text.PlainText
          color: Qt.alpha(Theme.muted, 0.95)
          font.pixelSize: Theme.tLabelM
        }
        TextField {
          width: parent.width
          value: root.dArgs
          onEdited: (v) => root.dArgs = v
          onCommitted: (v) => root.dArgs = v
        }

        Text {
          text: Lang.tr("bind.cat")
          textFormat: Text.PlainText
          color: Qt.alpha(Theme.muted, 0.95)
          font.pixelSize: Theme.tLabelM
        }
        Dropdown {
          width: parent.width
          options: BindsConfig.categories
          value: root.dCat
          onPicked: (v) => root.dCat = v
        }

        Text {
          width: parent.width
          visible: root.dErr !== ""
          wrapMode: Text.WordWrap
          text: root.dErr
          textFormat: Text.PlainText
          color: Theme.danger
          font.pixelSize: Theme.tLabelM
        }

        Row {
          spacing: 8
          Btn {
            variant: "filled"
            text: Lang.tr("bind.save")
            onClicked: root.save()
          }
          Btn {
            variant: "text"
            text: Lang.tr("bind.cancel")
            onClicked: root.reset()
          }
        }
      }
    }
  }
}
