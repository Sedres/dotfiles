import QtQuick
import qs.services
import qs.components

// Un apartado de primer nivel del panel —una TAREA, no un mundo— con sus
// secciones debajo. Son EXCLUYENTES: abrir uno cierra el otro.
//
// ── El acordeón, y por qué ────────────────────────────────────────────────
// Son tres cosas distintas. Con los apartados abiertos a la vez la lista
// mezclaba "Distribución" (niri) con "Colores" (shell) sin más pista que el
// nombre, y con hasta diez secciones en cada uno, el segundo bloque quedaría
// fuera de la ventana sin que se note que se puede desplazar. Cerrando los otros,
// la barra siempre cabe entera.
//
// ── Por qué el apartado NO es el mundo ────────────────────────────────────
// Este componente no sabe de qué archivo sale cada sección, y no debe saberlo.
// Con dos apartados pasaba que coincidían: «niri» era el mundo y «Shell» el
// mundo. Al cortar por TAREA esa coincidencia se rompe —«Apariencia» junta la
// paleta de la shell con el marco y la animación de niri— y un apartado que
// mezcla mundos no puede abrir un archivo único. Aquí solo se pinta lo que
// es navegación; de qué mundo es cada sección lo sabe `ConfigPanel`, que es
// quien reparte los valores.
//
// ── Lo que cambia en el rediseño ──────────────────────────────────────────
// El apartado lleva su icono DENTRO de un cuadrado redondeado de 40 px con
// superficie propia, y su título a 16 px. Antes el icono iba suelto en medio
// de la fila y el título a 14, y las secciones de los dos mundos —
// "Distribución" y "Colores"— se parecían tanto que no se veía de un vistazo en
// cuál estabas. Con la ficha de icono y el título grande, el nivel se lee solo
// sin necesidad del punto de acento.
//
// Las secciones NO son un `Repeater` de modelo fijo sino sobre
// `ConfigPanel.visibleSections(...)`: en búsqueda, la lista se reconstruye con
// solo lo que casa, y por eso el componente no guarda su propia lista.
Item {
  id: root

  required property string groupId
  required property string title
  required property string icon
  required property string currentSection

  signal sectionSelected(string id)

  width: parent ? parent.width : 0
  height: head.height + (root.expanded && !root.singleSection ? body.implicitHeight : 0)

  // Un apartado abierto lo dice con su icono en acento y el texto en acento, y
  // además su cabecera se queda con una superficie: son las dos señales de en
  // qué mundo estás, y hacen falta las dos porque las listas se parecen.
  readonly property bool expanded: ConfigPanel.openGroup === root.groupId
  readonly property bool singleSection: ConfigPanel.visibleSections(root.groupId).length === 1

  function toggle(): void {
    if (root.singleSection) {
      var secs = ConfigPanel.visibleSections(root.groupId)
      ConfigPanel.openGroup = root.groupId
      if (secs.length > 0) root.sectionSelected(secs[0].id)
      return
    }
    // Solo cambia el apartado. La sección a la que hay que saltar la decide
    // shell.qml, en un `onOpenGroupChanged` común a los dos grupos: aquí solo
    // se tocaría para un grupo y el otro se quedaría en su sección, que es
    // exactamente el caso que se veía (abrir "Shell" desde niri y seguir con la
    // página de "Distribución" al lado de la lista de la Shell).
    ConfigPanel.openGroup = root.expanded ? "" : root.groupId
  }

  // ══════════════════════════════════════════════════════════════════════
  // Cabecera del apartado
  // ══════════════════════════════════════════════════════════════════════
  Item {
    id: head
    width: parent.width
    height: 60

    Rectangle {
      anchors.fill: parent
      anchors.leftMargin: 4
      anchors.rightMargin: 4
      radius: Theme.radiusL
      color: root.expanded
        ? Theme.surface(Theme.sBase)
        : (headArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent")
      Behavior on color { ColorAnimation { duration: Theme.motionShort } }
    }

    // El icono en su cuadrado. 40 px es el tamaño de la ficha de icono de
    // Material; el radio `radiusM` (12) es el de la escala para un elemento
    // mediano, y no el `pill` de un 40 que sería un círculo.
    Rectangle {
      id: headIconBox
      anchors.left: parent.left
      anchors.leftMargin: 14
      anchors.verticalCenter: parent.verticalCenter
      width: 40
      height: 40
      radius: Theme.radiusM
      color: root.expanded ? Theme.accentSoft : Theme.surface(Theme.sBase)
      Behavior on color { ColorAnimation { duration: Theme.motionShort } }

      Icon {
        anchors.centerIn: parent
        kind: root.icon
        size: 20
        color: root.expanded ? Theme.accent
                              : (headArea.containsMouse ? Theme.foreground
                                                        : Qt.alpha(Theme.muted, 0.95))
        Behavior on color { ColorAnimation { duration: Theme.motionShort } }
      }
    }

    Text {
      anchors.left: headIconBox.right
      anchors.leftMargin: 14
      anchors.right: chevron.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      text: root.title
      color: root.expanded ? Theme.foreground : Qt.alpha(Theme.foreground, 0.92)
      font.pixelSize: Theme.tTitleM
      font.weight: Font.DemiBold
      elide: Text.ElideRight
      Behavior on color { ColorAnimation { duration: Theme.motionShort } }
    }

    // Galón ABAJO como glifo, apuntando a la derecha cuando el apartado está
    // abierto. Estaría dibujado con dos cápsulas cruzadas "como el Chevron de
    // la shell", y el galón de la shell es eso porque la shell no trae la
    // fuente. El panel sí, y un caret de verdad pesa menos y no hay que
    // calibrar dos coordenadas para que quede centrado.
    Item {
      id: chevron
      width: 16
      height: 16
      visible: !root.singleSection
      anchors.right: parent.right
      anchors.rightMargin: 16
      anchors.verticalCenter: parent.verticalCenter
      // -90° sobre un caret-abajo lo deja horizontal mirando a la derecha
      rotation: root.expanded ? -90 : 0
      Behavior on rotation { NumberAnimation { duration: Theme.motionMed; easing.type: Easing.OutCubic } }

      Icon {
        anchors.centerIn: parent
        kind: "caret-down"
        size: 14
        color: Qt.alpha(Theme.muted, root.expanded ? 1 : 0.85)
      }
    }

    MouseArea {
      id: headArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggle()
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  // Secciones
  // ══════════════════════════════════════════════════════════════════════
  // `y: head.height` es obligatorio: sin él el Column se dibuja en su y=0 y las
  // secciones caen ENCIMA de la cabecera de su propio apartado. El alto ya lo
  // suma root.height, así que el espacio estaba bien reservado y el fallo era
  // solo de pintado.
  Column {
    id: body
    y: head.height
    width: parent.width
    spacing: Theme.rowGap
    height: root.expanded && !root.singleSection ? body.implicitHeight : 0
    clip: true
    Behavior on height { NumberAnimation { duration: Theme.motionMed; easing.type: Easing.OutCubic } }

    Repeater {
      model: ConfigPanel.visibleSections(root.groupId)

      delegate: Item {
        id: sec
        required property var modelData
        width: parent ? parent.width : 0
        // El encabezado de bloque NO es un nivel nuevo ni se pulsa: son 34 px de
        // texto que dicen en qué grupo de cosas estás metido. Sin él, diez
        // entradas en una columna se leen como diez y hay que recorrer la lista
        // entera para encontrar una; con él se leen como cuatro.
        //
        // Se pinta en la PRIMERA sección de cada bloque (`first`), que es lo que
        // `_markBlocks` calculó, y no en todas: si no, cada entrada repetiría el
        // título del grupo y el encabezado dejaría de separar nada.
        readonly property bool showHead: modelData.sub !== "" && modelData.first === true
        height: (sec.showHead ? 34 : 0) + 48

        Text {
          anchors.left: parent.left
          anchors.leftMargin: 26
          anchors.right: parent.right
          anchors.rightMargin: 12
          anchors.bottom: secRow.top
          anchors.bottomMargin: 6
          visible: sec.showHead
          text: sec.modelData.sub
          // 12 px y en `muted`: tiene que leerse como un rótulo, no competir con
          // el nombre de la sección, que es a lo que se entra.
          color: Qt.alpha(Theme.muted, 0.8)
          font.pixelSize: Theme.tLabelM
          font.weight: Font.DemiBold
          elide: Text.ElideRight
        }

          Item {
            id: secRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 48

          readonly property bool isActive: modelData.id === root.currentSection
          // Solo en búsqueda: cuántas filas casan. En el nav normal sale "3" en
          // todas y no aporta nada.
          readonly property bool showCount: ConfigPanel.searching

          Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 4
            // Píldora, no `radiusM`: en Ajustes de Android la sección activa es
            // una cápsula, y es la forma que más se lee de un vistazo. Antes era
            // `radiusPill` (15) sobre una fila de 36, o sea casi una cápsula con
            // las esquinas cortadas.
            radius: Theme.pill(height)
            color: secRow.isActive
              ? Theme.accentSoft
              : secArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.motionShort } }
          }

          Icon {
            anchors.left: parent.left
            anchors.leftMargin: 26
            anchors.verticalCenter: parent.verticalCenter
            kind: sec.modelData.icon
            size: 18
            color: secRow.isActive ? Theme.accent
                                    : (secArea.containsMouse ? Theme.foreground
                                                             : Qt.alpha(Theme.muted, 0.95))
            Behavior on color { ColorAnimation { duration: Theme.motionShort } }
          }

          Text {
            anchors.left: parent.left
            anchors.leftMargin: 54
            anchors.right: count.left
            anchors.rightMargin: secRow.showCount ? 6 : 12
            anchors.verticalCenter: parent.verticalCenter
            text: sec.modelData.title
            color: secRow.isActive ? Theme.accent : Qt.alpha(Theme.foreground, 0.92)
            font.pixelSize: Theme.tBodyM
            font.weight: secRow.isActive ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
            Behavior on color { ColorAnimation { duration: Theme.motionShort } }
          }

          // Recuento de resultados, solo al buscar: un chip con el número de filas
          // que casan, para poder saltarse una sección de un vistazo.
          Rectangle {
            id: count
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            height: 20
            radius: Theme.pill(height)
            visible: secRow.showCount
            color: Theme.surface(Theme.sHigh)

            Text {
              anchors.centerIn: parent
              text: ConfigPanel.searchCount(sec.modelData.id)
              color: Qt.alpha(Theme.muted, 0.95)
              font.pixelSize: Theme.tLabelM
              font.weight: Font.DemiBold
            }
          }

          MouseArea {
            id: secArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.sectionSelected(sec.modelData.id)
          }
        }
      }
    }
  }
}
