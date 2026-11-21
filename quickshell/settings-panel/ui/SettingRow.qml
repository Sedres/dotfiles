import QtQuick
import qs.services

// Una fila de ajuste. Dos disposiciones:
//   · de lado: etiqueta a la izquierda, control a la derecha (ventanas normales);
//   · apilada: etiqueta arriba y control debajo (ventanas estrechas).
// El tipo del ajuste (ConfigPanel.defById) decide el control. Los tipos que
// todavía no tienen editor en v2 se muestran como pendientes y no se tocan.
Item {
  id: root

  required property var modelData
  property bool grouped: false
  property bool last: false

  readonly property string defId: String(root.modelData)
  readonly property var def: ConfigPanel.defById(root.defId)
  readonly property bool modified: ConfigPanel.isModified(root.defId)
  readonly property string type: root.def ? String(root.def.type) : ""
  readonly property bool supported: ["bool", "enum", "int", "float", "string", "action", "color", "netmethod", "nettext", "netapply"].indexOf(root.type) >= 0
    || (root.type === "string" && root.def !== null && root.def.picker !== undefined)
  readonly property bool stacked: root.width < 480
  readonly property int pad: root.grouped ? 14 : 10
  readonly property int inset: root.grouped ? Theme.cardPadX : 20
  readonly property bool sliderable: (root.type === "int" || root.type === "float")
    && ConfigPanel.hasSlider(root.defId) && root.def.min !== undefined && root.def.max !== undefined

  readonly property Component pick: root.type === "netmethod" ? netMethodComp
    : root.type === "nettext" ? netTextComp
    : root.type === "netapply" ? netApplyComp
    : (root.def !== null && root.def.picker !== undefined) ? pickComp
    : root.type === "bool" ? boolComp
    : root.type === "enum" ? enumComp
    : root.type === "color" ? colorComp
    : (root.type === "int" || root.type === "float") ? numComp
    : root.type === "string" ? textComp
    : root.type === "action" ? actionComp
    : null

  Connections {
    target: Picker
    function onPicked(id, path): void {
      if (id === root.defId) ConfigPanel.setValue(root.defId, path)
    }
  }

  // Valor que pinta el control. Se relee al cambiar la base o los archivos.
  property var shown: null

  function sync(): void {
    // Un desplegable con opciones de catálogo (temas, terminales…) pide su lista:
    // sin esto el selector se queda con la última opción que tenía guardada.
    if (root.def && root.def.optionsFrom !== undefined) ConfigPanel.askCatalog(root.def)
    if (!root.def || !root.supported || root.type === "action") return
    root.shown = ConfigPanel.valueOf(root.defId)
  }

  onDefChanged: Qt.callLater(root.sync)
  Component.onCompleted: root.sync()

  Connections {
    target: ConfigPanel
    function onBaselineChanged(): void { root.sync() }
  }
  Connections {
    target: NiriConfig
    function onValuesReloaded(): void { root.sync() }
  }
  Connections {
    target: ShellConfig
    function onValuesReloaded(): void { root.sync() }
  }

  // La altura la deciden los contenedores de abajo (Row o Column), que sí
  // recalculan su alto cuando cambia el texto. Así no hay solapes.
  readonly property var activeBox: root.stacked ? stackBox : sideBox
  implicitHeight: root.pad * 2 + activeBox.height
  height: implicitHeight

  // Separador entre filas de la misma tarjeta; la última no lleva.
  Rectangle {
    visible: root.grouped && !root.last
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.inset
    anchors.rightMargin: root.inset
    anchors.bottom: parent.bottom
    height: Theme.hairline
    color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
  }

  // Marca de «modificado»: una barra de acento pegada al borde.
  Rectangle {
    width: 3
    height: Math.max(0, root.height - 24)
    radius: 2
    anchors.left: parent.left
    anchors.leftMargin: root.grouped ? Theme.cardPadX - 10 : 8
    anchors.verticalCenter: parent.verticalCenter
    color: Theme.accent
    opacity: root.modified ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.motionMed } }
  }

  // ── De lado: etiqueta a la izquierda, control a la derecha ────────────────
  Row {
    id: sideBox
    visible: !root.stacked
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.inset
    anchors.rightMargin: root.inset
    anchors.verticalCenter: parent.verticalCenter
    spacing: 24

    Column {
      id: sideLabels
      width: sideBox.width - sideCtl.width - sideBox.spacing
      anchors.verticalCenter: parent.verticalCenter
      spacing: 4
      RowLabel {}
    }

    Item {
      id: sideCtl
      width: sideLoader.item ? sideLoader.item.width : 0
      height: sideLoader.item ? sideLoader.item.height : 0
      anchors.verticalCenter: parent.verticalCenter
      Loader {
        id: sideLoader
        active: !root.stacked
        sourceComponent: root.pick
      }
    }
  }

  // ── Apilada: etiqueta arriba, control debajo ──────────────────────────────
  Column {
    id: stackBox
    visible: root.stacked
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.inset
    anchors.rightMargin: root.inset
    anchors.top: parent.top
    anchors.topMargin: root.pad
    spacing: 12

    Column {
      id: stackLabels
      width: parent.width
      spacing: 4
      RowLabel {}
    }

    Item {
      id: stackCtl
      width: parent.width
      height: stackLoader.item ? stackLoader.item.height : 0
      Loader {
        id: stackLoader
        active: root.stacked
        sourceComponent: root.pick
      }
    }
  }

  // Un ajuste de acción con aviso (p. ej. «Conectando…» o un fallo) lo enseña
  // debajo de la etiqueta, como hace el panel actual.
  readonly property bool actionNoteActive: root.type === "action"
    && ConfigPanel.actionFila === root.defId && ConfigPanel.actionAviso !== ""

  // Filas expandibles (el cable, cada perfil): pulsar la fila despliega su formulario.
  MouseArea {
    anchors.fill: parent
    z: -1
    enabled: root.def !== null && root.def.expandable === true
    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: ConfigPanel.runAction(root.def.expandAction)
  }

  // Etiqueta y descripción. Se instancia una vez por disposición.
  component RowLabel: Item {
    width: parent.width
    height: labelTxt.height + (descTxt.visible ? descTxt.height + 4 : 0) + (noteTxt.visible ? noteTxt.height + 4 : 0)

    Text {
      id: labelTxt
      width: parent.width
      text: root.def ? String(root.def.label) : root.defId
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      color: root.supported ? Theme.foreground : Qt.alpha(Theme.foreground, 0.6)
      font.pixelSize: Theme.tBodyL
      lineHeight: 1.25
      height: implicitHeight
    }

    Text {
      id: descTxt
      anchors.top: labelTxt.bottom
      anchors.topMargin: 4
      width: parent.width
      visible: root.def !== null && root.def.desc !== undefined && String(root.def.desc) !== ""
      text: root.def && root.def.desc ? String(root.def.desc) : ""
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      color: Qt.alpha(Theme.muted, 0.92)
      font.pixelSize: Theme.tBodyM
      lineHeight: 1.25
      height: implicitHeight
    }

    Text {
      id: noteTxt
      anchors.top: descTxt.visible ? descTxt.bottom : labelTxt.bottom
      anchors.topMargin: 4
      width: parent.width
      visible: !root.supported || root.actionNoteActive || root.noteNet !== ""
      text: root.actionNoteActive ? ConfigPanel.actionAviso
          : root.noteNet !== "" ? root.noteNet
          : Lang.tr("row.pending")
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      color: (root.actionNoteActive || root.noteNet !== "")
          ? ((root.actionNoteActive && ConfigPanel.actionFallo) || (root.type === "netapply" && Devices.formError !== "")
             ? Theme.danger : Theme.accent)
          : Qt.alpha(Theme.muted, 0.7)
      font.pixelSize: Theme.tLabelM
      height: implicitHeight
    }
  }

  Component {
    id: boolComp
    Switch {
      checked: root.shown === true
      onToggled: (v) => ConfigPanel.setValue(root.defId, v)
    }
  }

  Component {
    id: enumComp
    Item {
      readonly property var opts: ConfigPanel.optionsOf(root.def)
      readonly property var labs: ConfigPanel.labelsOf(root.def)
      readonly property bool segmented: opts.length > 0 && opts.length <= 3
      implicitWidth: segmented ? 300 : 260
      width: root.stacked ? stackCtl.width : implicitWidth
      implicitHeight: 40
      height: implicitHeight
      Segment {
        visible: parent.segmented
        anchors.fill: parent
        options: parent.opts
        labels: parent.labs
        value: String(root.shown)
        onPicked: (v) => ConfigPanel.setValue(root.defId, v)
      }
      Dropdown {
        visible: !parent.segmented
        anchors.fill: parent
        options: parent.opts
        labels: parent.labs
        value: String(root.shown)
        onPicked: (v) => ConfigPanel.setValue(root.defId, v)
      }
    }
  }

  Component {
    id: numComp
    Item {
      readonly property int dec: root.def.decimals !== undefined ? root.def.decimals
                                 : (root.type === "float" ? 2 : 0)
      implicitWidth: root.sliderable ? 320 : 140
      width: root.stacked ? stackCtl.width : implicitWidth
      implicitHeight: 40
      height: implicitHeight
      Slider {
        visible: root.sliderable
        anchors.fill: parent
        from: root.def.min !== undefined ? Number(root.def.min) : 0
        to: root.def.max !== undefined ? Number(root.def.max) : 100
        step: root.def.step !== undefined ? Number(root.def.step) : 1
        decimals: dec
        unit: root.def.unit !== undefined ? String(root.def.unit) : ""
        value: Number(root.shown) || 0
        onMoved: (v) => ConfigPanel.setValue(root.defId, v)
      }
      NumberField {
        visible: !root.sliderable
        anchors.fill: parent
        from: root.def.min !== undefined ? Number(root.def.min) : -Infinity
        to: root.def.max !== undefined ? Number(root.def.max) : Infinity
        decimals: dec
        unit: root.def.unit !== undefined ? String(root.def.unit) : ""
        value: Number(root.shown) || 0
        onCommitted: (v) => ConfigPanel.setValue(root.defId, v)
      }
    }
  }

  Component {
    id: colorComp
    ColorInput {
      value: root.shown !== null ? String(root.shown) : "#000000"
      onCommitted: (v) => ConfigPanel.setValue(root.defId, v)
    }
  }

  Component {
    id: pickComp
    PathPicker {
      value: root.shown !== null ? String(root.shown) : ""
      picker: String(root.def.picker)
      title: root.def ? String(root.def.label) : ""
      defId: root.defId
    }
  }

  // Red: el formulario se lee y se escribe en Devices (el borrador).
  readonly property string noteNet: root.type === "netapply"
    ? (Devices.formError !== "" ? Devices.formError
       : (Devices.formVivo !== "" ? Lang.trf("net.vivo", { d: Devices.formVivo }) : ""))
    : ""

  Component {
    id: netMethodComp
    Segment {
      width: root.stacked ? stackCtl.width : 260
      height: 40
      enabled: Devices.formListo && !Devices.formAplicando
      options: ["auto", "manual"]
      labels: [Lang.tr("net.auto"), Lang.tr("net.manual")]
      value: Devices.borrador.manual ? "manual" : "auto"
      onPicked: (v) => Devices.setBorrador("manual", v === "manual")
    }
  }

  Component {
    id: netTextComp
    TextField {
      width: root.stacked ? stackCtl.width : 280
      enabled: Devices.formListo && !Devices.formAplicando && Devices.borrador.manual
      value: root.def && root.def.campo !== undefined ? String(Devices.borrador[root.def.campo] || "") : ""
      onCommitted: (v) => Devices.setBorrador(root.def.campo, v)
    }
  }

  Component {
    id: netApplyComp
    Item {
      implicitWidth: netApplyBtn.implicitWidth
      width: root.stacked ? stackCtl.width : implicitWidth
      implicitHeight: 40
      height: implicitHeight
      Btn {
        id: netApplyBtn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        variant: "tonal"
        text: Devices.formAplicando ? Lang.tr("net.aplicando") : (root.def && root.def.button ? String(root.def.button) : "")
        enabled: Devices.formListo && !Devices.formAplicando
        onClicked: ConfigPanel.runAction(root.def.action)
      }
    }
  }

  Component {
    id: textComp
    TextField {
      width: root.stacked ? stackCtl.width : 280
      value: root.shown !== null ? String(root.shown) : ""
      onCommitted: (v) => ConfigPanel.setValue(root.defId, v)
    }
  }

  Component {
    id: actionComp
    Item {
      id: actionItem
      readonly property bool busy: ConfigPanel.actionCorriendo && ConfigPanel.actionFila === root.defId
      readonly property bool hasSecond: root.def !== null && root.def.button2 !== undefined && root.def.action2 !== undefined
      readonly property bool armed2: actionItem.armed2Flag
      property bool armed2Flag: false
      implicitWidth: row.implicitWidth
      width: root.stacked ? stackCtl.width : implicitWidth
      implicitHeight: 40
      height: implicitHeight

      Timer {
        id: disarm
        interval: 4000
        onTriggered: actionItem.armed2Flag = false
      }

      Row {
        id: row
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Btn {
          visible: actionItem.hasSecond
          variant: "text"
          tint: actionItem.armed2 ? Theme.danger : Theme.accent
          text: actionItem.armed2 ? Lang.tr("dev.forgetConfirm")
              : (root.def && root.def.button2 !== undefined ? String(root.def.button2) : "")
          enabled: !actionItem.busy
          onClicked: {
            if (!(root.def && root.def.confirm2)) {
              ConfigPanel.runAction(root.def.action2)
              return
            }
            if (!actionItem.armed2) {
              actionItem.armed2Flag = true
              disarm.restart()
              return
            }
            disarm.stop()
            actionItem.armed2Flag = false
            ConfigPanel.runAction(root.def.action2)
          }
        }

        Btn {
          visible: actionItem.busy || (root.def !== null && root.def.button !== undefined && String(root.def.button) !== "")
          variant: "tonal"
          text: actionItem.busy ? Lang.tr("wp.looking")
              : (root.def && root.def.button ? String(root.def.button) : "")
          enabled: !actionItem.busy
          onClicked: ConfigPanel.runAction(root.def.action)
        }
      }
    }
  }
}
