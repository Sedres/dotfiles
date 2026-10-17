import QtQuick
import qs.services
import qs.components
import qs.components.controls

// La lista de atajos, agrupada por las categorías del propio archivo (los
// comentarios `── … ──` de keybinds.kdl), con el formulario para editar uno y el
// botón para añadir.
//
// ── Por qué una lista propia y no el motor de ajustes ───────────────────────
// El resto del panel son AJUSTES: `clave valor`, una fila por clave, con su
// interruptor o su campo. Un atajo no encaja en ninguna de esas formas —es una
// tecla, una acción con argumentos y cuatro flags, y se agrupa por categorías que
// no son las del panel—, así que tratarlo como un ajuste habría sido forzar el
// molde hasta romperlo. Aquí hay una lista de verdad, y el motor genérico no
// toca ni uno de estos binds.
//
// La categoría no se inventa: se lee la del comentario del archivo, para que
// editar desde el panel y editar a mano se vea igual.
Column {
  id: root

  readonly property string file: BindsConfig.file

  // Qué atajo se está editando, por su línea (la identidad que da el script) y
  // el borrador del que se está creando. Son excluyentes: o editas uno de la
  // lista o estás añadiendo uno nuevo.
  property int editingLine: -1
  property bool adding: false
  property var draft: null

  spacing: Theme.cardGap

  // ── Nuevo atajo ───────────────────────────────────────────────────────────
  // Se pinta ARRIBA, antes de la lista. El botón de añadir vive en la cabecera
  // de cada categoría, así que la categoría del nuevo atajo es la de ese botón:
  // no hay que elegirla en un desplegable aparte.
  Column {
    width: parent.width
    spacing: 8
    visible: root.adding

    Text {
      width: parent.width
      text: Lang.trf("binds.newIn", { c: (root.draft && root.draft.category !== "" ? root.draft.category : Lang.tr("binds.noCategory")) })
      color: Theme.foreground
      font.pixelSize: Theme.tLabelL
      font.weight: Font.DemiBold
      elide: Text.ElideRight
    }

    // El borrador se viste como una fila abierta. El editor no trae superficie
    // propia —dentro de la lista la pone la fila—, así que aquí, suelto arriba,
    // se la da esta pieza: misma forma y misma barra de acento que la fila que
    // se abre, para que sea el mismo gesto.
    Rectangle {
      width: parent.width
      radius: Theme.radiusL
      color: Theme.surface(Theme.sHigh)
      height: draftEditor.implicitHeight

      Rectangle {
        width: 3
        height: Math.max(0, parent.height - 24)
        radius: Theme.pill(width)
        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.accent
      }

      BindEditor {
        id: draftEditor
        width: parent.width
        onSaved: (payload) => root._saveDraft(payload)
        onCancelled: root.adding = false
      }
    }
  }

  // ── Aviso de error ────────────────────────────────────────────────────────
  // El último error del script (una línea que ya no existe, el archivo movido…).
  // Va aquí y no en el pie del panel porque el pie habla de los ajustes con
  // valor; esto es otra cosa.
  Text {
    width: parent.width
    visible: BindsConfig.lastError !== ""
    text: Lang.trf("binds.writeErr", { e: BindsConfig.lastError })
    color: Theme.danger
    font.pixelSize: Theme.tLabelM
    wrapMode: Text.WordWrap
  }

  // ── Estado vacío ──────────────────────────────────────────────────────────
  Text {
    width: parent.width
    visible: BindsConfig.loaded && BindsConfig.binds.length === 0
    text: Lang.tr("binds.empty")
    color: Qt.alpha(Theme.muted, 0.8)
    font.pixelSize: Theme.tBodyM
  }

  // ── Las categorías ────────────────────────────────────────────────────────
  Repeater {
    model: BindsConfig.groups

    delegate: Rectangle {
      id: card
      width: root.width
      radius: Theme.radiusXxl
      color: Theme.surface(Theme.sBase)
      border.color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
      border.width: Theme.hairline
      height: body.height + Theme.cardPadY * 2

      Column {
        id: body
        x: Theme.cardPadX
        y: Theme.cardPadY
        width: card.width - Theme.cardPadX * 2
        spacing: 8

        // Cabecera de la categoría: título, cuántos atajos, y el «+» para añadir
        // uno JUSTO aquí. Con anclas y no un `Row` con un separador de
        // `parent.width - 400`: en una tarjeta estrecha esa resta sale negativa
        // y el «+» se montaba encima del título.
        Item {
          width: parent.width
          height: 36

          BindIconButton {
            id: addBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            kind: "plus"
            color: Theme.accent
            onClicked: root._startAdd(modelData.category)
          }

          Text {
            id: catCount
            anchors.right: addBtn.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.binds.length
            color: Qt.alpha(Theme.muted, 0.8)
            font.pixelSize: Theme.tLabelM
          }

          Text {
            anchors.left: parent.left
            anchors.right: catCount.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: (modelData.category !== "" ? modelData.category : Lang.tr("binds.noCategory"))
            color: Theme.foreground
            font.pixelSize: Theme.tTitleM
            font.weight: Font.DemiBold
            elide: Text.ElideRight
          }
        }

        // ── Los atajos de esta categoría ───────────────────────────────────
        Repeater {
          // Ojo: este `modelData` es el del Repeater de FUERA (la categoría), no
          // el de este: la binding se evalúa en el ámbito del delegado de la
          // categoría. Dentro del delegado de abajo, `modelData` ya es el atajo.
          model: modelData.binds

          delegate: Rectangle {
            id: rowCard
            width: body.width
            radius: Theme.radiusL
            // En reposo, la ficha de siempre; abierta, un escalón de superficie
            // para decir «esta fila es la que está en el editor». NO un borde:
            // eso dibujaría un recuadro DENTRO de la tarjeta de la categoría,
            // que es justo lo que se quita con la edición en línea.
            color: rowCard.editing
              ? Theme.surface(Theme.sHigh)
              : (rowArea.containsMouse ? Theme.surface(Theme.sHigh) : Theme.surface(Theme.sBase))
            height: rowCard.editing ? rowEditor.height : 56
            Behavior on color { ColorAnimation { duration: Theme.motionShort } }

            readonly property bool editing: root.editingLine === modelData.line

            // La marca de «abierta»: una barra de acento de 3 px pegada al borde
            // izquierdo, la MISMA forma que usa una fila de ajustes tocada y la
            // selección de la barra lateral. Un solo gesto para un solo
            // significado en todo el panel.
            Rectangle {
              width: 3
              height: Math.max(0, parent.height - 24)
              radius: Theme.pill(width)
              anchors.left: parent.left
              anchors.leftMargin: 4
              anchors.verticalCenter: parent.verticalCenter
              color: Theme.accent
              opacity: rowCard.editing ? 1 : 0
              Behavior on opacity { NumberAnimation { duration: Theme.motionShort } }
            }

            // El clic que abre y cierra, SOLO en reposo: abierta, el ratón tiene
            // que poder entrar en sus campos. Va antes que el contenido para que
            // los botones de la derecha queden por encima suyo.
            MouseArea {
              id: rowArea
              anchors.fill: parent
              hoverEnabled: true
              enabled: !rowCard.editing
              cursorShape: Qt.PointingHandCursor
              onClicked: root._toggle(modelData.line)
            }

            // ── En reposo: la combinación y el resumen ──────────────────────
            Item {
              id: rest
              visible: !rowCard.editing
              anchors.fill: parent

              // La combinación, en una pastilla monoespaciada: es lo que se
              // busca de un vistazo al recorrer la lista. El ancho sigue a la
              // tecla, pero con un TOPE: una combinación larga sin límite se
              // comía la columna de la acción y descuadraba la fila. Con el
              // tope, el texto se acorta con puntos suspensivos.
              Rectangle {
                id: keyBadge
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(keyLabel.implicitWidth + 20, Math.max(64, rowCard.width * 0.42))
                height: 30
                radius: Theme.radiusS
                color: Theme.surface(Theme.sHigh)

                Text {
                  id: keyLabel
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: 10
                  anchors.rightMargin: 10
                  anchors.verticalCenter: parent.verticalCenter
                  text: modelData.key
                  color: Theme.foreground
                  font.family: "monospace"
                  font.pixelSize: Theme.tLabelM
                  elide: Text.ElideRight
                }
              }

              Column {
                anchors.left: keyBadge.right
                anchors.leftMargin: 14
                anchors.right: buttons.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                  width: parent.width
                  text: root._actionText(modelData)
                  color: Theme.foreground
                  font.pixelSize: Theme.tBodyM
                  elide: Text.ElideRight
                }

                Text {
                  width: parent.width
                  visible: root._flagsText(modelData) !== ""
                  text: root._flagsText(modelData)
                  color: Qt.alpha(Theme.muted, 0.75)
                  font.pixelSize: Theme.tLabelM
                  elide: Text.ElideRight
                }
              }

              Row {
                id: buttons
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                BindIconButton {
                  kind: "pencil-simple"
                  onClicked: root._toggle(modelData.line)
                }
                BindIconButton {
                  kind: "trash-simple"
                  color: Theme.danger
                  onClicked: root._remove(modelData.line)
                }
              }
            }

            // ── Abierta: el editor, EN LA PROPIA FILA ───────────────────────
            // Con un `Loader` y no un `BindEditor` directo: hay ~100 atajos, y
            // crear cien editores —con sus campos, sus capturas de teclado y sus
            // enlaces— para no enseñar ninguno es tirar trabajo. El `Loader`
            // inactivo no crea el objeto; solo existe el de la fila abierta.
            Loader {
              id: rowEditor
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              // La altura SÍ hay que atarla, y a `implicitHeight`: el `Loader`,
              // al descargar el ítem, se quedaba con la última que tuvo (537 px),
              // y con ella la tarjeta de la categoría crecía y ya no encogía
              // —«el cuadro de fuera se quedaba grande»—. Y se lee el
              // `implicitHeight` del ítem, no su `height`, porque el `Loader` le
              // escribe el suyo a `height` y esa binding se cae. Sin ítem, 0.
              height: item ? item.implicitHeight : 0
              active: rowCard.editing
              sourceComponent: bindEditorComp
              onLoaded: {
                // El ancho del editor tiene que SEGUIR al del cargador.
                // Asignarlo una sola vez (`item.width = rowEditor.width`) lo
                // dejaba «congelado» en el ancho que tenía al abrirse: al
                // encoger la ventana, el recuadro se quedaba grande. Con una
                // `Qt.binding` se recalcula en cada redimensionado.
                item.width = Qt.binding(function() { return rowEditor.width })
                item.load(modelData)
                item.saved.connect((payload) => root._save(modelData.line, payload))
                item.cancelled.connect(() => root._cancel())
                item.removed.connect(() => root._remove(modelData.line))
              }
            }
          }
        }
      }
    }
  }

  Component {
    id: bindEditorComp
    BindEditor {}
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Acciones
  // ══════════════════════════════════════════════════════════════════════════

  function _toggle(line): void {
    root.adding = false
    root.editingLine = root.editingLine === line ? -1 : line
  }

  function _startAdd(category): void {
    root.editingLine = -1
    root.draft = BindsConfig.newBindTemplate()
    root.draft.category = category
    draftEditor.load(root.draft)
    root.adding = true
  }

  function _save(line, payload): void {
    root.editingLine = -1
    BindsConfig.saveBind(line, payload)
  }

  function _saveDraft(payload): void {
    root.adding = false
    BindsConfig.addBind(payload)
  }

  function _remove(line): void {
    root.editingLine = -1
    BindsConfig.removeBind(line)
  }

  function _cancel(): void {
    root.editingLine = -1
    root.adding = false
  }

  // ── Texto derivado ────────────────────────────────────────────────────────

  function _actionText(b): string {
    var a = (b.actions && b.actions.length > 0) ? b.actions[0] : null
    if (!a) return Lang.tr("binds.noAction")
    if (a.kind === "spawn") return Lang.trf("binds.runs", { a: (a.args || []).join(" ") })
    if (a.kind === "spawn-sh") return Lang.trf("binds.shell", { a: (a.args && a.args[0]) || "" })
    var t = ((a.command || "") + " " + (a.args || []).join(" ")).trim()
    return t === "" ? Lang.tr("binds.noAction") : t
  }

  function _flagsText(b): string {
    var f = b.flags || {}
    var out = []
    if (f.allowWhenLocked) out.push(Lang.tr("binds.flagLock"))
    if (f.repeat === false) out.push(Lang.tr("binds.flagNoRepeat"))
    if (f.allowInhibiting === false) out.push(Lang.tr("binds.flagInhibited"))
    if (f.cooldownMs !== null && f.cooldownMs !== undefined)
      out.push(Lang.trf("binds.flagCooldown", { n: f.cooldownMs }))
    return out.join(" · ")
  }
}
