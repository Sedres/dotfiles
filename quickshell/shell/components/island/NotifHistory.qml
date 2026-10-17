import QtQuick
import qs.services

// Historial de notificaciones de la vista "hoy" (pill central expandido),
// REDISEÑADO como tarjetas únicas por app (estilo Android 16 / Windows 11):
//  - Una tarjeta redondeada por app en vez de "cabecera grande + filas sueltas".
//  - Cabecera de tarjeta: icono en chip circular con TINTE determinista por app
//    (hash del nombre → hue, el color de identidad de los centros modernos) y
//    badge de recuento en la esquina cuando hay más de una; muestra SIEMPRE la
//    última notificación (nombre + hora relativa + resumen + cuerpo).
//  - Las anteriores se despliegan DENTRO de la misma tarjeta (filas finas con
//    separadores) con un pie "N anteriores ▾ / Ocultar ▴"; clic en la cabecera
//    o en el pie pliega/despliega. El estado plegado se recuerda por app.
//  - Hora RELATIVA ("ahora", "hace 5 min", "ayer", "el lunes", "24 sep"), que
//    se refresca cada 30 s solo mientras la vista está abierta.
//  - Borrar SIN iconos de papelera: arrastra hacia la izquierda cualquier
//    notificación — la última (cabecera de la tarjeta) o las desplegadas — y
//    se elimina. En la barra solo quedan silenciar y borrar todo.
Item {
  id: root

  // ── Glifos (Symbols Nerd Font / Material, codepoints ya verificados) ───────
  readonly property string glyphBell: String.fromCodePoint(0xF009A)       // md-bell
  readonly property string glyphBellOff: String.fromCodePoint(0xF009B)    // md-bell_off
  // md-delete lo pinta también DayAgenda: está en Glyphs.

  // ── Hora relativa ──────────────────────────────────────────────────────────
  // Marca de tiempo que fuerza a re-evaluar las etiquetas.
  //
  // La puerta es `Today.active`, NO `root.visible`. `Item.visible` no se hereda
  // de los padres: la instancia de Island.qml nunca le asigna `visible`, así que
  // `root.visible` era `true` de por vida y el Timer despertaba cada 30 s con la
  // isla cerrada, invalidando `nowTick` y re-evaluando todas las etiquetas de
  // fecha de la lista. Lo que manda aquí es el estado del padre (`Island.today`,
  // que es `Today.active`), y es justo cuando se ven las horas.
  property int nowTick: 0
  Timer {
    interval: 30000
    running: Today.active
    repeat: true
    onTriggered: root.nowTick++
  }

  readonly property var _weekdays: ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
  readonly property var _monthsShort: ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

  function fmtRelative(ms: int): string {
    root.nowTick; // dependencia: re-evalúa cuando el Timer avanza la marca
    var now = new Date();
    var d = new Date(ms);
    var diff = now.getTime() - ms;
    if (diff < 60000)
      return "ahora";
    var min = Math.floor(diff / 60000);
    if (min < 60)
      return "hace " + min + " min";
    var hrs = Math.floor(min / 60);
    if (hrs < 24)
      return "hace " + hrs + " h";
    var today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    var day0 = new Date(d.getFullYear(), d.getMonth(), d.getDate());
    var days = Math.round((today.getTime() - day0.getTime()) / 86400000);
    if (days <= 0)
      return "hoy";
    if (days === 1)
      return "ayer";
    if (days < 7)
      return "el " + root._weekdays[d.getDay()];
    return root._monthsShort[d.getMonth()] + " " + d.getDate();
  }

  // ── Tinte determinista por app (hash FNV-1a del nombre → hue) ──────────────
  function appColor(name: string): color {
    var s = name.length > 0 ? name : "(sin app)";
    var h = 2166136261;
    for (var i = 0; i < s.length; i++) {
      h ^= s.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    return Qt.hsla(((h >>> 0) % 360) / 360, 0.55, 0.60, 1);
  }

  // Texto legible sobre un fondo de color (blanco u oscuro según luminancia).
  function badgeFg(c: color): string {
    return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.6 ? "#0d1117" : "#ffffff";
  }

  // ── Cabecera: título + acciones ────────────────────────────────────────────
  Item {
    id: bar
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: 44

    Text {
      id: title
      anchors.left: parent.left
      anchors.leftMargin: 18
      anchors.verticalCenter: parent.verticalCenter
      text: Lang.tr("notif.title")
      color: Settings.muted
      font.pixelSize: 12
      font.weight: Font.DemiBold
      textFormat: Text.PlainText
    }

    Row {
      anchors.right: parent.right
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      spacing: 8

      IconButton {
        glyph: Notifications.muted ? root.glyphBellOff : root.glyphBell
        color: Notifications.muted ? Settings.accent : Settings.muted
        onClicked: Notifications.toggleMuted()
      }

      IconButton {
        glyph: Glyphs.mdDelete
        color: Settings.muted
        opacity: Notifications.history.count > 0 ? 1 : 0.45
        onClicked: {
          if (Notifications.history.count > 0)
            Notifications.clearHistory();
        }
      }
    }

    // La rueda sobre la barra ("Notificaciones" + iconos) scrollea la lista
    // de tarjetas: esta franja no tiene scroll propio, y la de tarjetas
    // (debajo) ya scrollea con su propio Flickable — sin doble disparo
    // porque no se solapan.
    WheelHandler {
      onWheel: (wheel) => {
        var dy = wheel.angleDelta.y
        if (dy === 0) return
        wheel.accepted = true
        var step = dy / 120 * 96
        list.contentY = Math.max(0, Math.min(
          list.contentHeight - list.height, list.contentY - step))
      }
    }
  }

  // ── Lista: tarjeta única por app ───────────────────────────────────────────
  ListView {
    id: list
    anchors.top: bar.bottom
    anchors.topMargin: 8
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    clip: true
    spacing: 10
    model: Notifications.groupedHistory

    delegate: Item {
      id: g
      required property string appName
      required property string appIcon
      required property int total
      required property bool collapsed
      required property string itemsJson

      property var items: JSON.parse(g.itemsJson)
      // La cabecera muestra SIEMPRE la última; las demás se despliegan dentro.
      readonly property int olderCount: Math.max(0, g.items.length - 1)
      readonly property int rowH: 44

      width: list.width
      // 64 cabecera + (pie 32 + cierre 6) si hay más de una + filas si está
      // desplegado. Con Behavior, el pliegue anima la altura de la tarjeta.
      height: 64 + (g.total > 1 ? 38 + (g.collapsed ? 0 : g.olderCount * g.rowH) : 0)
      Behavior on height {
        NumberAnimation {
          duration: 220
          easing.type: Easing.OutCubic
        }
      }

      // ── Tarjeta ──
      Rectangle {
        id: card
        anchors.fill: parent
        radius: 16
        color: Qt.alpha(Settings.foreground, headHover.hovered ? 0.09 : 0.05)
        border.color: Qt.alpha(Settings.foreground, 0.06)
        border.width: 1
        clip: true
        Behavior on color {
          ColorAnimation {
            duration: 140
          }
        }

        // ── Cabecera de la tarjeta: icono tintado + última notificación ──
        // Muestra SIEMPRE la última notificación y se borra ARRASTRÁNDOLA a
        // la izquierda (igual que las filas); el clic sin arrastre
        // pliega/despliega el grupo.
        Item {
          id: head
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          height: 64
          clip: true

          // ── Franja roja de borrado ──
          Rectangle {
            anchors.right: parent.right
            width: Math.max(0, -headContent.x)
            height: parent.height
            radius: 14
            color: "#e04a4a"
            clip: true

            Text {
              anchors.right: parent.right
              anchors.rightMargin: 24
              anchors.verticalCenter: parent.verticalCenter
              text: "✕"
              font.pixelSize: 15
              font.weight: Font.Bold
              color: "#ffffff"
              textFormat: Text.PlainText
            }
          }

          // Contenido deslizable: el cursor lo marca como interactivo y el
          // clic SIN arrastre pliega/despliega (el resto va después).
          Item {
            id: headContent
            width: parent.width
            height: parent.height

            Rectangle {
              anchors.fill: parent
              radius: 14
              color: Qt.alpha(Settings.foreground, headHover.hovered ? 0.04 : 0)
              Behavior on color {
                ColorAnimation {
                  duration: 120
                }
              }
            }
            HoverHandler {
              id: headHover
              cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
              onTapped: Notifications.toggleGroup(g.appName)
            }

            // Chip circular con el tinte de la app (Windows 11).
            Item {
              id: hc
              anchors.left: parent.left
              anchors.leftMargin: 14
              anchors.verticalCenter: parent.verticalCenter
              width: 40
              height: 40

              Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.alpha(root.appColor(g.appName), 0.18)
              }
              Rectangle {
                anchors.fill: parent
                radius: width / 2
                border.color: Qt.alpha(root.appColor(g.appName), 0.5)
                border.width: 1
                color: "transparent"
              }
              Image {
                id: chipImage
                anchors.centerIn: parent
                width: 24
                height: 24
                source: appIcon.startsWith("/") ? appIcon : appIcon.startsWith("file://") ? appIcon : ""
                sourceSize.width: 48
                sourceSize.height: 48
                fillMode: Image.PreserveAspectCrop
                visible: source !== "" && status === Image.Ready
              }
              Text {
                anchors.centerIn: parent
                visible: !chipImage.visible
                text: appName.length > 0 ? appName.charAt(0).toUpperCase() : "!"
                color: root.appColor(g.appName)
                font.pixelSize: 16
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
              }
            }

            // Badge con el recuento (esquina del chip, como el grupo de Android).
            Rectangle {
              id: badge
              visible: g.total > 1
              anchors.left: hc.right
              anchors.leftMargin: -7
              anchors.top: hc.top
              anchors.topMargin: -4
              height: 16
              width: badgeText.implicitWidth + 10
              radius: 8
              color: root.appColor(g.appName)
              border.color: Settings.background
              border.width: 1.5

              Text {
                id: badgeText
                anchors.centerIn: parent
                text: g.total > 99 ? "99+" : g.total
                color: root.badgeFg(parent.color)
                font.pixelSize: 9
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
              }
            }

            // Texto: nombre + hora relativa (arriba), última notificación (abajo).
            Text {
              id: appLabel
              anchors.left: hc.right
              anchors.leftMargin: 12
              anchors.right: timeText.left
              anchors.rightMargin: 8
              anchors.top: parent.top
              anchors.topMargin: 10
              elide: Text.ElideRight
              text: g.appName
              color: Settings.foreground
              font.pixelSize: 13
              font.weight: Font.DemiBold
              textFormat: Text.PlainText
            }

            Text {
              id: timeText
              anchors.right: parent.right
              anchors.rightMargin: 14
              anchors.top: parent.top
              anchors.topMargin: 11
              text: root.fmtRelative(g.items[0].time)
              color: Settings.muted
              font.pixelSize: 10
              textFormat: Text.PlainText
            }

            // Punto rojo si la última es crítica (urgencia 2).
            Rectangle {
              anchors.right: timeText.left
              anchors.rightMargin: 6
              anchors.verticalCenter: timeText.verticalCenter
              width: 5
              height: 5
              radius: 2.5
              color: Theme.danger
              visible: g.items[0].urgency === 2
            }

            // Última notificación (resumen + cuerpo), siempre visible.
            Text {
              id: lastSummary
              anchors.left: hc.right
              anchors.leftMargin: 12
              anchors.right: parent.right
              anchors.rightMargin: 14
              anchors.top: parent.top
              anchors.topMargin: 28
              elide: Text.ElideRight
              text: g.items[0].summary
              color: g.items[0].urgency === 2 ? "#ff9b9b" : Settings.foreground
              font.pixelSize: 12
              font.weight: Font.DemiBold
              textFormat: Text.PlainText
            }
            Text {
              anchors.left: hc.right
              anchors.leftMargin: 12
              anchors.right: parent.right
              anchors.rightMargin: 14
              anchors.top: parent.top
              anchors.topMargin: 44
              elide: Text.ElideRight
              visible: g.items[0].body !== ""
              text: g.items[0].body
              color: Settings.muted
              font.pixelSize: 11
              textFormat: Text.PlainText
            }
          }
          // ── Arrastrar la cabecera a la izquierda borra la última ──
          DragHandler {
            id: headSwipe
            target: headContent
            xAxis.enabled: true
            xAxis.minimum: -head.width
            xAxis.maximum: 0
            yAxis.enabled: false
            dragThreshold: 8

            onActiveChanged: {
              // Ojo: las funciones del Item `head` NO se resuelven por
              // nombre pelado desde este handler (Quickshell → Reference
              // "headSettle is not defined"); hay que llamarlas por id.
              if (!headSwipe.active)
                head.headSettle();
            }
          }

          function headSettle(): void {
            if (headContent.x <= -head.width * 0.35) {
              headOutAnim.myIndex = g.items[0].listIndex;
              headOutAnim.restart();
            } else {
              headBackAnim.restart();
            }
          }

          NumberAnimation {
            id: headOutAnim
            target: headContent
            property: "x"
            to: -head.width
            duration: 220
            easing.type: Easing.InCubic
            property int myIndex: -1
            onFinished: {
              // Se resetea ANTES de borrar: `remove` reconstruye el
              // modelo y destruye el delegado; escribir aquí después
              // pisaría un objeto ya destruido (TypeError en el log).
              headContent.x = 0;
              if (myIndex >= 0 && myIndex < Notifications.history.count) {
                Notifications.history.remove(myIndex, 1);
              }
            }
          }

          NumberAnimation {
            id: headBackAnim
            target: headContent
            property: "x"
            to: 0
            duration: 200
            easing.type: Easing.OutCubic
          }
        }

        // ── Notificaciones anteriores (despliegue dentro de la tarjeta) ──
        Column {
          id: rows
          anchors.top: head.bottom
          width: parent.width
          height: g.collapsed ? 0 : g.olderCount * g.rowH
          visible: g.total > 1
          Behavior on height {
            NumberAnimation {
              duration: 220
              easing.type: Easing.OutCubic
            }
          }
          clip: true

          Repeater {
            model: g.items.slice(1)

            delegate: Item {
              id: row
              required property var modelData
              // El índice del Repeater no se inyecta solo cuando el
              // delegado usa `required`: hay que declararlo (evita el
              // "ReferenceError: index is not defined" del separador).
              required property int index

              width: rows.width
              height: g.rowH

              // Índice capturado para eliminar en `history` (el scope JS del
              // DragHandler no ve el `index`; se usa `row.li` por id).
              readonly property int li: modelData.listIndex
              property bool _swiping: false

              // Separador fino con las filas anteriores.
              Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 14
                height: 1
                color: Qt.alpha(Settings.foreground, 0.06)
                visible: index > 0
              }

              // ── Franja roja de borrado ──
              Rectangle {
                anchors.right: parent.right
                width: Math.max(0, -content.x)
                height: parent.height
                radius: 12
                color: "#e04a4a"
                clip: true

                Text {
                  anchors.right: parent.right
                  anchors.rightMargin: 22
                  anchors.verticalCenter: parent.verticalCenter
                  text: "✕"
                  font.pixelSize: 14
                  font.weight: Font.Bold
                  color: "#ffffff"
                  textFormat: Text.PlainText
                }
              }

              // ── Contenido deslizable ──
              Item {
                id: content
                width: parent.width
                height: parent.height

                Rectangle {
                  anchors.fill: parent
                  radius: 12
                  color: Qt.alpha(Settings.foreground, swipeHover.hovered ? 0.05 : 0)
                  Behavior on color {
                    ColorAnimation {
                      duration: 120
                    }
                  }
                }
                HoverHandler {
                  id: swipeHover
                }

                // Punto de urgencia crítica.
                Rectangle {
                  anchors.left: parent.left
                  anchors.leftMargin: 22
                  anchors.verticalCenter: parent.verticalCenter
                  width: 5
                  height: 5
                  radius: 2.5
                  color: Theme.danger
                  visible: modelData.urgency === 2
                }

                Column {
                  anchors.left: parent.left
                  anchors.leftMargin: 34
                  anchors.right: rowTime.left
                  anchors.rightMargin: 10
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: 1

                  Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: modelData.summary
                    color: modelData.urgency === 2 ? "#ff9b9b" : Settings.foreground
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                  }
                  Text {
                    width: parent.width
                    elide: Text.ElideRight
                    visible: modelData.body !== ""
                    text: modelData.body
                    color: Settings.muted
                    font.pixelSize: 11
                    textFormat: Text.PlainText
                  }
                }

                Text {
                  id: rowTime
                  anchors.right: parent.right
                  anchors.rightMargin: 14
                  anchors.top: parent.top
                  anchors.topMargin: 12
                  text: root.fmtRelative(modelData.time)
                  color: Settings.muted
                  font.pixelSize: 10
                  textFormat: Text.PlainText
                }
              }

              // ── Deslizar para borrar ──
              DragHandler {
                id: swipe
                target: content
                xAxis.enabled: true
                xAxis.minimum: -row.width
                xAxis.maximum: 0
                yAxis.enabled: false
                dragThreshold: 8

                onActiveChanged: {
                  if (swipe.active)
                    row._swiping = true;
                  else if (row._swiping) {
                    row._swiping = false;
                    row.settle();
                  }
                }
              }

              function settle(): void {
                if (content.x <= -row.width * 0.35) {
                  outAnim.myIndex = row.li;
                  outAnim.restart();
                } else {
                  row.slideBack();
                }
              }

              function slideBack(): void {
                backAnim.restart();
              }

              NumberAnimation {
                id: outAnim
                target: content
                property: "x"
                to: -row.width
                duration: 220
                easing.type: Easing.InCubic
                property int myIndex: -1
                onFinished: {
                  content.x = 0;
                  if (myIndex >= 0 && myIndex < Notifications.history.count) {
                    Notifications.history.remove(myIndex, 1);
                  }
                }
              }

              NumberAnimation {
                id: backAnim
                target: content
                property: "x"
                to: 0
                duration: 200
                easing.type: Easing.OutCubic
              }
            }
          }
        }

        // ── Pie "N anteriores / Ocultar" (solo con más de una) ──
        Item {
          id: foot
          anchors.top: rows.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          visible: g.total > 1

          MouseArea {
            id: footArea
            anchors.fill: parent
            anchors.topMargin: 2
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Notifications.toggleGroup(g.appName)
          }

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 6
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            radius: 10
            color: Qt.alpha(Settings.foreground, footArea.containsMouse ? 0.08 : 0)
            Behavior on color {
              ColorAnimation {
                duration: 130
              }
            }
          }
          Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 3
            text: g.collapsed ? (g.olderCount === 1 ? "1 anterior" : g.olderCount + " anteriores") + "  ▾" : "Ocultar  ▴"
            color: Settings.muted
            font.pixelSize: 11
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
          }
        }
      }
    }
  }

  // ── Estado vacío ───────────────────────────────────────────────────────────
  Item {
    anchors.top: list.top
    anchors.topMargin: 40
    anchors.horizontalCenter: parent.horizontalCenter
    visible: Notifications.history.count === 0
    width: parent.width

    Column {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: 10

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.glyphBellOff
        font.family: Theme.fontSymbols
        font.pixelSize: 40
        color: Qt.alpha(Settings.muted, 0.35)
        textFormat: Text.PlainText
      }
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: Lang.tr("notif.empty")
        color: Settings.foreground
        font.pixelSize: 13
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
      }
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: Lang.tr("notif.emptyHint")
        color: Settings.muted
        font.pixelSize: 11
        textFormat: Text.PlainText
      }
    }
  }
}
