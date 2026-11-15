import QtQuick
import qs.services

// Editor de evento de la vista "hoy": la hoja que ocupa la BANDA de agenda (la
// que se despliega bajo el carrusel) para crear o editar un evento. El
// formulario y la agenda son dos contenidos del MISMO hueco, así que abrir,
// guardar o cancelar no mueve nada del resto de la vista.
//
// Lo monta un Loader que lo DESTRUYE al cerrar, así el formulario siempre nace
// limpio: los TextInput no heredan el texto del evento anterior (con un `text`
// enlazado al modelo, la primera pulsación rompe el binding en Qt y el campo se
// quedaría con el texto viejo en la siguiente apertura).
//
//  - Modos: "new" (evento en blanco para el día elegido en el carrusel) y
//    "edit:<id>" (precargado). La fecha es la del día elegido: se cambia
//    recorriendo el carrusel, así que no hace falta un selector de fecha
//    compitiendo por el espacio.
//  - Campos: título, todo el día, inicio y fin (con − / + de 15 min, para no
//    depender del teclado), lugar, notas y color (el mismo de los puntos del
//    carrusel y de las franjas de la agenda).
//  - Validación en el sitio antes de tocar el servicio: título obligatorio y,
//    si no es todo el día, el fin posterior al inicio. El error se lee en la
//    línea de estado, no en un diálogo.
//  - Teclado: Enter guarda, Escape cancela; al abrir, el foco cae en el título
//    (con un guard acotado: re-afirma el foco durante el primer tramo de la
//    apertura, mientras la ventana lo pide, y solo si no hay ya otro campo con
//    el foco, para no robárselo a Lugar o a Notas).
//  - Teclado: Enter guarda, Escape cancela; al abrir, el foco cae en el título
//    (con un guard acotado: re-afirma el foco durante el primer tramo de la
//    apertura, mientras la ventana lo pide, y solo si no hay ya otro campo con
//    el foco, para no robárselo a Lugar o a Notas).
//  - Emojis: el título lleva un botón a la derecha que abre un popup compacto
//    (EmojiPop) y los inserta en el punto del cursor. NO se usa el selector de
//    Mod+.: ese ocupa toda la píldora y, al abrirse, cierra la vista «hoy» y con
//    ella este formulario a medias, que es justo lo que se quiere evitar.
//  - Backend: agenda LOCAL (Events → ~/.config/shell/events.json). Sin cuentas,
//    sin OAuth, sin red.
Item {
  id: root

  readonly property bool editing: Today.editorMode !== "new" && Today.editorMode !== ""

  // ── Estado del formulario ─────────────────────────────────────────────────
  property string title: ""
  property string start: "09:00"
  property string end: "10:00"
  property bool allDay: false
  property string location: ""
  property string notes: ""
  property string color: ""
  property string error: ""
  // Marca de que ESTA hoja es la que está guardando. El Timer de "cerrar al
  // terminar de guardar" espera la fase "done" del almacén, pero esa fase es
  // global: también queda en "done" tras un borrado o un deshacer. Sin esta
  // marca, abrir la hoja con el almacén en "done" la cerraba sola a los 60 ms
  // (por eso había que pinchar dos veces). Con ella, "done" solo cierra la hoja
  // si el guardado es el suyo.
  property bool guardando: false

  readonly property int rowGap: 6

  // Rellena el formulario desde el evento a editar o desde cero. Se llama al
  // terminar de crearse la hoja (los hijos ya existen: `complete()` de los
  // hijos va antes que el de la raíz, así que los campos de hora están vivos).
  function seed(): void {
    var ev = Today.editingEvent
    if (ev) {
      root.title = ev.title !== undefined ? ev.title : ""
      root.start = (ev.start !== undefined && ev.start !== "") ? ev.start : "09:00"
      root.end = (ev.end !== undefined && ev.end !== "") ? ev.end : Today.addHour(root.start, 60)
      root.allDay = ev.allday === true
      root.location = ev.location !== undefined ? ev.location : ""
      root.notes = ev.notes !== undefined ? ev.notes
        : (ev.desc !== undefined ? ev.desc : "")
      root.color = ev.color !== undefined ? ev.color : ""
    } else {
      root.start = Today.defaultStart(Today.selectedDate)
      root.end = Today.addHour(root.start, 60)
      root.title = ""
      root.allDay = false
      root.location = ""
      root.notes = ""
      root.color = ""
    }
    root.error = ""
    startTime.set(root.start)
    endTime.set(root.end)
  }

  function nudge(which: string, minutes: int): void {
    if (which === "start") {
      root.start = Today.addHour(root.start, minutes)
      // El fin nunca se queda detrás del inicio: si el inicio lo sobrepasa, el
      // fin se pega a una hora más (como en cualquier agenda).
      if (root.end <= root.start) {
        root.end = Today.addHour(root.start, 60)
        endTime.set(root.end)
      }
      startTime.set(root.start)
    } else {
      var next = Today.addHour(root.end, minutes)
      root.end = next <= root.start ? Today.addHour(root.start, 60) : next
      endTime.set(root.end)
    }
    root.error = ""
  }

  function save(): void {
    if (Events.phase === "saving") return
    var t = root.title.trim()
    if (t === "") { root.error = Lang.tr("ev.err.noTitle"); return }
    if (!root.allDay && root.end <= root.start) {
      root.error = Lang.tr("ev.err.endBeforeStart")
      return
    }
    root.error = ""
    root.guardando = true
    var payload = {
      title: t,
      date: Today.selectedDate,
      start: root.allDay ? "" : root.start,
      end: root.allDay ? "" : root.end,
      allday: root.allDay,
      location: root.location,
      notes: root.notes,
      color: root.color
    }
    if (root.editing) payload.id = Today.editingEvent.id
    if (root.editing) Events.updateEvent(payload)
    else Events.createEvent(payload)
  }

  Component.onCompleted: root.seed()

  // Guard de foco (patrón del lanzador, pero ACOTADO): al abrir, el foco del
  // título lo puede pisar la activación de la ventana cuando el compositor
  // concede el teclado (el foco forzado no sobrevive a la activación de Qt, que
  // restaura según `focus:` de la cadena), así que se re-afirma durante el
  // primer tramo de la apertura.
  // A diferencia del lanzador —que solo tiene un campo y por eso puede
  // re-afirmar siempre—, aquí hay varios: el guard solo re-afirma si NINGÚN
  // campo de la hoja tiene el foco y se detiene a los ~600 ms. Antes corría para
  // siempre y le robaba el foco a Lugar y a Notas nada más pinchar en ellos
  // (cada 60 ms volvían al título), así que era imposible escribir en esos dos
  // campos.
  Timer {
    interval: 60
    repeat: true
    running: true
    property int tries: 0
    onTriggered: {
      tries++
      if (root.parent && titleField && !root._fieldFocused()) titleField.forceActiveFocus()
      if (tries >= 10) stop()
    }
  }

  // ¿El foco de la ventana está en algún campo de la hoja? No vale
  // `root.activeFocus`: en Qt no sube de un TextInput a la raíz del formulario
  // (medido en este equipo: con el título enfocado, `titleField.activeFocus` es
  // true y `root.activeFocus` sigue false), así que se comprueba subiendo por
  // `parent` desde el item con foco hasta la raíz de la hoja.
  function _fieldFocused(): bool {
    var it = root.Window.activeFocusItem
    while (it) {
      if (it === root) return true
      it = it.parent
    }
    return false
  }

  // Al terminar de guardar, la hoja se cierra sola (el "Guardando…" ya se ha
  // visto; el resultado se lee en la agenda del día, que lo refresca al vuelo).
  Timer {
    interval: 60
    repeat: true
    running: root.guardando && Events.phase === "done"
    onTriggered: {
      root.guardando = false
      Today.closeEditor()
    }
  }

  // ── Fondo de la hoja ─────────────────────────────────────────────────────
  Rectangle {
    anchors.fill: parent
    color: Settings.surface
    radius: 16
    // Un pelo más alta que la tarjeta para que su borde de 1 px no se asome
    // por debajo al pintar encima.
    anchors.margins: 1
    border.color: Settings.glassActive ? Settings.glassEdge : "transparent"
    border.width: Settings.glassActive ? 1 : 0
  }

  // Come los clics que caen sobre la hoja para que no lleguen a la agenda de
  // debajo. Va declarado ANTES que los campos, así el ratón los alcanza a ellos.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
  }

  // El marco por dentro de la hoja es el MISMO que el de la agenda (14 a los
  // lados, 10 arriba y abajo: DayAgenda.padH/padTop/padBottom), para que cambiar
  // de agenda a formulario y al revés no dé un salto de unos píxeles.
  Column {
    anchors.fill: parent
    anchors.leftMargin: 14
    anchors.rightMargin: 14
    anchors.topMargin: 10
    anchors.bottomMargin: 10
    spacing: root.rowGap

    // ── Cabecera: qué se está haciendo + día + cerrar ───────────────────────
    Item {
      width: parent.width
      height: 24

      Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: root.editing ? Lang.tr("ev.edit") : Lang.tr("ev.new")
        color: Settings.foreground
        font.pixelSize: 13
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
      }

      // El día se lee aquí y se cambia recorriendo el carrusel (o con las
      // flechas del teclado).
      Rectangle {
        anchors.right: closeBtn.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        height: 22
        radius: 11
        color: Qt.alpha(Settings.accent, 0.12)
        border.color: Qt.alpha(Settings.accent, 0.40)
        border.width: 1
        width: dayLabel.implicitWidth + 18
        Text {
          id: dayLabel
          anchors.centerIn: parent
          text: Today.fmtHeader(Today.selectedDate)
          color: Settings.accent
          font.pixelSize: 10
          font.weight: Font.DemiBold
          textFormat: Text.PlainText
        }
      }

      Item {
        id: closeBtn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24
        Rectangle {
          anchors.fill: parent
          radius: 12
          color: Qt.alpha(Settings.foreground, closeHover.hovered ? 0.10 : 0)
        }
        Text {
          anchors.centerIn: parent
          text: String.fromCodePoint(0xF0156)   // md-close
          color: Settings.muted
          font.family: Theme.fontSymbols
          font.pixelSize: 12
          textFormat: Text.PlainText
        }
        HoverHandler {
          id: closeHover
          cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
          onTapped: Today.closeEditor()
        }
      }
    }

    // Filete bajo la cabecera: el MISMO recurso que el de la agenda (DayAgenda),
    // para que el formulario se lea como una hoja con cabecera y no como una
    // pila de campos. Separa el "qué evento" (título + día + cerrar) del cuerpo.
    Rectangle {
      width: parent.width
      height: 1
      color: Qt.alpha(Settings.foreground, 0.09)
    }

    // ── Título ─────────────────────────────────────────────────────────────
    Rectangle {
      id: titleBox
      width: parent.width
      height: 34
      radius: 17
      color: Qt.alpha(Settings.foreground, titleField.activeFocus ? 0.09 : 0.05)
      border.color: Qt.alpha(Settings.accent, titleField.activeFocus ? 0.55 : 0.18)
      border.width: 1
      Behavior on border.color { ColorAnimation { duration: 120 } }

      Text {
        text: Lang.tr("ev.titlePh")
        color: Settings.muted
        font.pixelSize: 12
        elide: Text.ElideRight
        visible: titleField.text === ""
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: emojiBtn.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
      }

      TextInput {
        id: titleField
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: emojiBtn.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        color: Settings.foreground
        selectionColor: Qt.alpha(Settings.accent, 0.4)
        selectedTextColor: Settings.foreground
        font.pixelSize: 13
        clip: true
        text: root.title
        onTextEdited: { root.title = text; root.error = "" }
        Keys.onReturnPressed: root.save()
        Keys.onEscapePressed: Today.closeEditor()
      }

      // Botón de emojis del título: abre el popup compacto (EmojiPop), que
      // inserta el emoji EN el título. No usa el selector de Mod+. a propósito:
      // aquel ocupa toda la píldora y, al abrirse, cierra la vista «hoy» y con
      // ella el formulario a medias. El icono es un emoji de la propia fuente
      // (Noto Color Emoji): para un botón de emojis es lo natural y no obliga a
      // inventar un código de glifo. Va pegado a la derecha del campo, así que
      // el texto y el marcador (los dos) terminan antes para no meterse debajo.
      Item {
        id: emojiBtn
        anchors.right: parent.right
        anchors.rightMargin: 5
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24

        Rectangle {
          anchors.fill: parent
          radius: 8
          color: Qt.alpha(Settings.foreground, emojiHover.hovered || emojiPop.showing ? 0.12 : 0)
          Behavior on color { ColorAnimation { duration: 120 } }
        }
        Text {
          anchors.centerIn: parent
          text: String.fromCodePoint(0x1F642)   // 🙂
          font.family: "Noto Color Emoji"
          font.pixelSize: 15
        }
        HoverHandler {
          id: emojiHover
          cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
          onTapped: emojiPop.showing ? emojiPop.close() : emojiPop.open()
        }
      }
    }

    // ── Horario: inicio y fin con − / + de 15 min + todo el día ─────────────
    Item {
      width: parent.width
      height: 43

      Item {
        id: startBox
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: 108
        height: 30

        Text {
          anchors.left: parent.left
          anchors.leftMargin: 2
          anchors.bottom: parent.top
          anchors.bottomMargin: 2
          text: Lang.tr("ev.start")
          color: Settings.muted
          font.pixelSize: 9
          font.weight: Font.DemiBold
          textFormat: Text.PlainText
        }
        TimeField {
          id: startTime
          anchors.fill: parent
          enabled: !root.allDay
          onNudged: (minutes) => root.nudge("start", minutes)
          onTyped: (value) => { root.start = value; root.error = "" }
        }
      }

      Item {
        id: endBox
        anchors.left: startBox.right
        anchors.leftMargin: 8
        anchors.bottom: parent.bottom
        width: 108
        height: 30

        Text {
          anchors.left: parent.left
          anchors.leftMargin: 2
          anchors.bottom: parent.top
          anchors.bottomMargin: 2
          text: Lang.tr("ev.end")
          color: Settings.muted
          font.pixelSize: 9
          font.weight: Font.DemiBold
          textFormat: Text.PlainText
        }
        TimeField {
          id: endTime
          anchors.fill: parent
          enabled: !root.allDay
          onNudged: (minutes) => root.nudge("end", minutes)
          onTyped: (value) => { root.end = value; root.error = "" }
        }
      }

      // Toggle "todo el día".
      Item {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 122
        height: 30

        Rectangle {
          anchors.fill: parent
          radius: 15
          color: root.allDay ? Qt.alpha(Settings.accent, 0.22)
            : Qt.alpha(Settings.foreground, 0.05)
          border.color: root.allDay ? Qt.alpha(Settings.accent, 0.55)
            : Qt.alpha(Settings.muted, 0.25)
          border.width: 1
          Behavior on color { ColorAnimation { duration: 120 } }
          Behavior on border.color { ColorAnimation { duration: 120 } }
        }
        Text {
          anchors.centerIn: parent
          text: root.allDay ? Lang.tr("cal.allDayOn") : Lang.tr("cal.allDay")
          color: root.allDay ? Settings.accent : Settings.foreground
          font.pixelSize: 10
          font.weight: Font.DemiBold
          textFormat: Text.PlainText
        }
        HoverHandler {
          cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
          onTapped: { root.allDay = !root.allDay; root.error = "" }
        }
      }
    }

    // ── Lugar ──────────────────────────────────────────────────────────────
    LineField {
      width: parent.width
      height: 30
      glyph: String.fromCodePoint(0xF034E)      // md-map-marker
      placeholder: Lang.tr("ev.placePh")
      value: root.location
      onEdited: (value) => { root.location = value }
    }

    // ── Notas ──────────────────────────────────────────────────────────────
    NotesField {
      width: parent.width
      height: 36
      value: root.notes
      onEdited: (value) => { root.notes = value }
    }

    // ── Color ──────────────────────────────────────────────────────────────
    Item {
      width: parent.width
      height: 22

      Text {
        anchors.left: parent.left
        anchors.leftMargin: 2
        anchors.verticalCenter: parent.verticalCenter
        text: Lang.tr("ev.color")
        color: Settings.muted
        font.pixelSize: 9
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
      }

      Row {
        anchors.left: parent.left
        anchors.leftMargin: 46
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Repeater {
          model: 6
          Item {
            id: swatch
            required property int index
            readonly property string key: root._colorKey(index)
            readonly property bool on: root.color === swatch.key
            width: 18
            height: 18

            Rectangle {
              anchors.fill: parent
              radius: 9
              color: Events.colorOf(swatch.key)
              scale: swatch.on ? 1 : 0.78
              opacity: swatch.on ? 1 : 0.5
              Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
              Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            // Punto en negativo + anillo: el mismo criterio de "elegido" que
            // el resto de selectores de la shell.
            Rectangle {
              anchors.centerIn: parent
              width: 6
              height: 6
              radius: 3
              color: Settings.background
              visible: swatch.on
            }
            Rectangle {
              anchors.fill: parent
              anchors.margins: -3
              radius: 12
              color: "transparent"
              border.color: Qt.alpha(Settings.foreground, 0.40)
              border.width: 1
              visible: swatch.on
            }
            HoverHandler {
              cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
              onTapped: root.color = swatch.key
            }
          }
        }
      }
    }

    // ── Estado + acciones ──────────────────────────────────────────────────
    Item {
      width: parent.width
      height: 32

      Text {
        anchors.left: parent.left
        anchors.right: actions.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.error !== "" ? root.error
          : (Events.phase === "saving" ? Lang.tr("ev.saving")
          : (Events.phase === "error" ? Events.lastError : ""))
        color: root.error !== "" || Events.phase === "error" ? Theme.danger : Settings.muted
        font.pixelSize: 10
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        textFormat: Text.PlainText
      }

      Row {
        id: actions
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        TextButton {
          text: Lang.tr("ev.cancel")
          color: Settings.muted
          onClicked: Today.closeEditor()
        }

        Item {
          width: 112
          height: 30
          Rectangle {
            anchors.fill: parent
            radius: 15
            color: (Events.phase === "saving" || root.title.trim() === "")
              ? Qt.alpha(Settings.accent, 0.35) : Settings.accent
            Behavior on color { ColorAnimation { duration: 120 } }
          }
          Text {
            anchors.centerIn: parent
            text: Events.phase === "saving" ? Lang.tr("ev.saving")
              : (root.editing ? Lang.tr("ev.save") : Lang.tr("ev.create"))
            color: Settings.background
            font.pixelSize: 11
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
          }
          HoverHandler {
            cursorShape: Qt.PointingHandCursor
          }
          TapHandler {
            onTapped: root.save()
          }
        }
      }
    }
  }

  // ── Popup de emojis del título ─────────────────────────────────────────────
  // Vive DENTRO de la hoja y no como superficie de la píldora: el selector de
  // emojis de siempre (Mod+.) ocupa toda la píldora y, al abrirse, cierra la
  // vista «hoy» y con ella este formulario a medias —justo lo que se quiere
  // evitar cuando solo se busca meter un emoji en el título—. Aquí solo inserta.
  //
  // Este MouseArea se come el clic que cae fuera del popup mientras está
  // abierto: en vez de colarse en el campo de debajo, cierra el popup. Va ANTES
  // del EmojiPop para que el popup quede por encima y sus clics no lleguen aquí.
  MouseArea {
    anchors.fill: parent
    visible: emojiPop.showing
    onClicked: emojiPop.close()
    z: 4
  }

  EmojiPop {
    id: emojiPop
    z: 5
    // Justo debajo del título y alineado con él. `titleBox.y` es relativo a la
    // columna, que va a 10 px del alto de la hoja (su topMargin), de ahí el
    // "10 + …". El alto restante lo llena hasta dejar 10 px de margen abajo (lo
    // mismo que la columna): como el ancho es fijo, el popup no se sale de la
    // banda, que es la que recorta.
    x: 14
    width: parent.width - 28
    y: 10 + titleBox.y + titleBox.height + 6
    height: Math.max(120, parent.height - y - 10)
    onPicked: (emoji) => root.insertEmoji(emoji)
    // Al cerrarse (Escape o clic fuera) el foco vuelve al título, que es donde
    // estaba antes de abrirlo: así se sigue escribiendo sin tocar nada.
    onShowingChanged: {
      if (!emojiPop.showing) titleField.forceActiveFocus()
    }
  }

  // Inserta un emoji en el título EN la posición del cursor. Se escribe sobre el
  // TextInput (rompe su binding a `root.title`, que es lo que hacen los demás
  // campos al teclear) y se devuelve el estado a `root.title`, que es lo que se
  // guarda. Deja el cursor detrás del emoji y devuelve el foco al título para
  // poder seguir escribiendo.
  function insertEmoji(e: string): void {
    var t = titleField.text
    var pos = titleField.cursorPosition
    if (pos < 0 || pos > t.length) pos = t.length
    titleField.text = t.slice(0, pos) + e + t.slice(pos)
    titleField.cursorPosition = pos + e.length
    root.title = titleField.text
    root.error = ""
    titleField.forceActiveFocus()
  }

  // Claves de la paleta de eventos, en el MISMO orden que Events.palette: "" es
  // el accent de los ajustes y las otras cinco son los tonos con los que se
  // pintan los puntos del carrusel y las franjas de la agenda.
  function _colorKey(i: int): string {
    var keys = ["", "green", "orange", "red", "purple", "cyan"]
    return i >= 0 && i < keys.length ? keys[i] : ""
  }

  // ── Campo de hora: − [09:00] +, 15 minutos por paso ──────────────────────
  // Se puede escribir (validando HH:MM) y también mover con los botones o con
  // las flechas ↑↓ del teclado. `set()` fija el texto a mano porque el campo no
  // lo enlaza al modelo: al escribir, Qt rompe el binding y los botones tienen
  // que poder mandar sobre el texto igual que el teclado.
  component TimeField: Rectangle {
    id: field
    signal nudged(int minutes)
    signal typed(string value)

    // Sin `property bool enabled` propio: se usa el `Item.enabled` heredado. Con
    // una propiedad declarada aquí, `enabled: !root.allDay` (en los dos usos)
    // escribía en la declarada y NO en la de Item, así que el campo se atenuaba
    // pero seguía aceptando texto y los ± de 15 min, y `onTyped` seguía
    // machacando root.start. Con el `enabled` de Item, desactivar el Rectangle
    // desactiva de verdad todo lo que lleva dentro.
    property string value: "09:00"

    function set(v: string): void {
      field.value = v
      input.text = v
      input.cursorPosition = v.length
    }

    radius: height / 2
    color: Qt.alpha(Settings.foreground, 0.05)
    border.color: Qt.alpha(Settings.accent, 0.18)
    border.width: 1
    opacity: enabled ? 1 : 0.35
    Behavior on opacity { NumberAnimation { duration: 120 } }

    TextInput {
      id: input
      anchors.centerIn: parent
      width: parent.width - 52
      horizontalAlignment: Text.AlignHCenter
      color: Settings.foreground
      font.pixelSize: 12
      font.weight: Font.DemiBold
      text: field.value
      validator: RegularExpressionValidator {
        // Qt admite estados intermedios con el ancla, así que se puede teclear
        // "09" antes del ":".
        regularExpression: /^([01]\d|2[0-3]):[0-5]\d$/
      }
      onTextEdited: field.typed(text)
      Keys.onUpPressed: field.nudged(15)
      Keys.onDownPressed: field.nudged(-15)
      Keys.onReturnPressed: field.set(text)
      Keys.onEscapePressed: Today.closeEditor()
    }

    Stepper {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      delta: -15
      onStepped: field.nudged(field.delta)
    }
    Stepper {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      delta: 15
      onStepped: field.nudged(field.delta)
    }
  }

  // Botón − / + de 15 minutos.
  component Stepper: Item {
    id: step
    property int delta: 15
    signal stepped(int minutes)

    width: 22
    height: 28
    Text {
      anchors.centerIn: parent
      text: step.delta < 0 ? "−" : "+"
      color: hover.hovered ? Settings.foreground : Settings.muted
      font.pixelSize: 15
      font.weight: Font.DemiBold
      textFormat: Text.PlainText
      Behavior on color { ColorAnimation { duration: 120 } }
    }
    HoverHandler {
      id: hover
      cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
      onTapped: step.stepped(step.delta)
    }
  }

  // Campo de texto de una línea: glifo a la izquierda y el nombre del campo
  // como texto atenuado mientras está vacío.
  component LineField: Rectangle {
    id: box
    signal edited(string value)

    property string glyph: ""
    property string placeholder: ""
    property string value: ""

    radius: height / 2
    color: Qt.alpha(Settings.foreground, 0.04)
    border.color: Qt.alpha(Settings.foreground, 0.10)
    border.width: 1

    Text {
      id: icon
      anchors.left: parent.left
      anchors.leftMargin: 11
      anchors.verticalCenter: parent.verticalCenter
      text: box.glyph
      color: Settings.muted
      font.family: Theme.fontSymbols
      font.pixelSize: 12
      textFormat: Text.PlainText
      opacity: 0.8
    }

    Text {
      anchors.left: icon.right
      anchors.leftMargin: 8
      anchors.right: parent.right
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      text: box.placeholder
      color: Qt.alpha(Settings.muted, 0.75)
      font.pixelSize: 11
      elide: Text.ElideRight
      visible: box.value === ""
    }

    TextInput {
      id: input
      anchors.left: icon.right
      anchors.leftMargin: 8
      anchors.right: parent.right
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      color: Settings.foreground
      selectionColor: Qt.alpha(Settings.accent, 0.4)
      selectedTextColor: Settings.foreground
      font.pixelSize: 11
      clip: true
      text: box.value
      onTextEdited: box.edited(text)
      Keys.onReturnPressed: root.save()
      Keys.onEscapePressed: Today.closeEditor()
    }
  }

  // Notas: dos líneas de alto con salto de línea real (TextInput con WordWrap
  // pasa a la segunda línea y de ahí no hay vuelta atrás).
  component NotesField: Rectangle {
    id: box
    signal edited(string value)

    property string value: ""

    radius: 10
    color: Qt.alpha(Settings.foreground, 0.04)
    border.color: Qt.alpha(Settings.foreground, 0.10)
    border.width: 1

    Text {
      id: icon
      anchors.left: parent.left
      anchors.leftMargin: 10
      anchors.top: parent.top
      anchors.topMargin: 8
      text: String.fromCodePoint(0xF021A)      // md-text-box
      color: Settings.muted
      font.family: Theme.fontSymbols
      font.pixelSize: 12
      textFormat: Text.PlainText
      opacity: 0.8
    }

    Text {
      anchors.left: icon.right
      anchors.leftMargin: 8
      anchors.right: parent.right
      anchors.rightMargin: 12
      anchors.top: parent.top
      anchors.topMargin: 7
      text: Lang.tr("ev.notesPh")
      color: Qt.alpha(Settings.muted, 0.75)
      font.pixelSize: 11
      elide: Text.ElideRight
      visible: box.value === ""
    }

    TextInput {
      id: area
      anchors.left: icon.right
      anchors.leftMargin: 8
      anchors.right: parent.right
      anchors.rightMargin: 10
      anchors.top: parent.top
      anchors.topMargin: 4
      height: parent.height - 8
      wrapMode: TextInput.WordWrap
      verticalAlignment: TextInput.AlignTop
      color: Settings.foreground
      selectionColor: Qt.alpha(Settings.accent, 0.4)
      selectedTextColor: Settings.foreground
      font.pixelSize: 11
      text: box.value
      onTextEdited: box.edited(text)
      Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
          var pos = area.cursorPosition
          area.text = area.text.slice(0, pos) + "\n" + area.text.slice(pos)
          area.cursorPosition = pos + 1
          e.accepted = true
        }
      }
      Keys.onEscapePressed: Today.closeEditor()
    }
  }
}
