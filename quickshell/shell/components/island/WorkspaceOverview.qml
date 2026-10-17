import QtQuick
import Quickshell
import qs.services

// Mini-tablero de los espacios de trabajo de niri, el contenido del aviso del
// pill que aparece al cambiar de workspace o al cambiar la ventana seleccionada.
//
// ── Qué pinta ────────────────────────────────────────────────────────────────
// UNA hilera, centrada, de un círculo por espacio. Cada círculo es la app que
// está ENFOCADA en ese espacio (el icono del tema del sistema, vía
// `Quickshell.iconPath`), y su ANILLO cuenta las ventanas que ese espacio
// tiene. Sin texto: ni título ni índice por ningún lado. El icono ya dice
// «qué», el anillo dice «dónde» y «cuánto», y repetir eso en una línea de
// cabecera solo compraría redundancia —el título y el icono de la misma app
// salían dos veces y una de las dos sobraba—.
//
// ── Cómo se lee ──────────────────────────────────────────────────────────────
//   • Espacio ACTIVO: círculo teñido de accent y anillo en accent (el idioma de
//     las burbujas del pill: círculo + color de estado).
//   • Espacio URGENTE: el anillo sube al rojo de aviso (`Theme.danger`).
//   • Espacio VACÍO: anillo tenue y un punto dentro: existe, está en el mapa,
//     pero no hay nada que tocar ahí todavía.
//   • El ANILLO es el contador de ventanas, y se REPARTE: tantos arcos como
//     ventanas tenga el espacio, todos iguales y con un hueco entre uno y el
//     siguiente. Una ventana = la vuelta entera (con su muesca a las 12); dos =
//     dos mitades enfrentadas; tres = tres tercios; cuatro = cuatro cuartos —los
//     mismos de antes—, y así. Cuantas más ventanas, más líneas partiendo el
//     anillo. A partir de `cap` el anillo se queda con esas líneas: por encima
//     ya no se cuentan de un vistazo, y «lleno de líneas» es toda la precisión
//     que saca un flash.
//   • Clic en un círculo = ir a ese espacio (`Workspaces.focus`): el aviso es
//     un mando, como las burbujas, y al aterrizar niri relanza el aviso.
//
// ── Qué grita el disparo ─────────────────────────────────────────────────────
// El círculo del espacio activo hace un «ping» de escala en cada flash (ver
// `pulse()`): cuando el disparo fue un cambio de SELECCIÓN dentro del mismo
// espacio (Alt+Tab) los iconos quizá no cambian —dos ventanas de la misma
// app—, y el ping dice «tu selección se movió en ESTE espacio» sin depender
// de que algo cambie de dibujo.
//
// ── Compacto a propósito ─────────────────────────────────────────────────────
// Cada celda mide 28 px y el hueco entre ellas 6; con un solo espacio el pill ni
// se estira (queda en su ancho de reposo). Los mismos 28/6 que usa Island.qml
// para el morph del pill, de modo que el ancho del aviso no necesita su propia
// geometría.
//
// El contador va EN EL ANILLO, no debajo del círculo, justo por eso: debajo
// sumaba alto (círculo + hueco + barra) y el aviso tenía que pedirle al pill el
// alto del OSD para que cupiera. Enrollado en el aro el contador no añade nada:
// lo más alto de la celda es el conjunto círculo + anillo, 24 px (20 + 2 de
// anillo por lado), que cabe de sobra en los 28 que el pill deja de contenido en
// reposo. Así el aviso cabe en el ALTO DE REPOSO del pill: el pill ya no crece
// hacia arriba ni hacia abajo al aparecer, solo (y como mucho) a lo ancho, y
// solo con muchos espacios.
Item {
  id: root

  // Output del que se enseña la lista. Cada pantalla pone el suyo; el aviso es
  // de dónde estás TÚ, en esa pantalla (ver `Workspaces.forOutput`).
  property string outputName: ""

  readonly property var items: Workspaces.forOutput(root.outputName)

  // Geometría fija: celda de 28 px por espacio y 6 de aire, los mismos que
  // usa Island.qml para el ancho del morph.
  readonly property int cellW: 28
  readonly property int gap: 6
  readonly property real cellsWidth: root.items.length * root.cellW
    + Math.max(0, root.items.length - 1) * root.gap

  // El diámetro de los círculos de app. 20 px en una celda de 28 deja un aire
  // de 4 a cada lado; es lo que pide el icono del tema sin que la hilera robe
  // territorio al pill.
  readonly property int dotD: 20

  // El contador de ventanas: el anillo se REPARTE en tantos arcos iguales como
  // ventanas tenga el espacio, uno por ventana. Como el reparto es sobre la
  // vuelta entera, el anillo no cambia de tamaño ni de sitio con el número —solo
  // el número de líneas—, así que todas las celdas miden lo mismo y la hilera
  // queda alineada: una fila de puntos sueltos (o de casillas de ancho variable)
  // crecía y encogía, y a este tamaño eso se leía como manchas de distinto
  // ancho, que es justo lo que afeaba el conjunto.
  readonly property int cap: 8

  // El aire entre un arco y el siguiente, en píxeles (no en grados): así la
  // separación se ve igual con dos arcos que con ocho, que es lo que hace que
  // las líneas se lean como líneas y no como un anillo roto.
  readonly property real lineGap: 2

  // El trazo del anillo: 2 px, un punto más grueso que los 1.5 del `border` que
  // llevaba el círculo, porque ahora el anillo carga con el contador y tiene que
  // leerse a 20 px de diámetro.
  readonly property real ringW: 2

  // El diámetro EXTERIOR del anillo: 24, que con el trazo de 2 deja la línea
  // central en radio 11 —ENTERA por fuera del borde del círculo (radio 10) y
  // pegada a él—. Fuera es donde se lee: el anillo comparte borde con el relleno
  // del círculo, y el accent del activo sobre el accent del relleno se comería el
  // trazo. Sobre el fondo (negro) del pill, en cambio, tiene contraste de sobra
  // en los tres estados. La geometría va en enteros a propósito (24 y 2): con
  // medidas fraccionarias el trazo cae a caballo del borde, medio dentro y medio
  // fuera, y vuelve el problema del contraste —comprobado midiendo el render—.
  readonly property real ringD: root.dotD + 4

  // La app de la ventana seleccionada de un espacio (su "app activa"): el
  // `app_id` de la franja `selected`, o "" si el espacio está vacío.
  function _focusApp(ws: var): string {
    for (var j = 0; j < ws.windows.length; j++) {
      if (ws.windows[j].selected) return ws.windows[j].appId
    }
    return ""
  }

  // ── El «ping» del círculo activo ───────────────────────────────────────────
  // Lo dispara el island (`wsMap.pulse()`) en cada flash. La escala del
  // círculo del espacio activo sigue a `pulseScale`, un valor compartido: el
  // Repeater re-crea las celdas con cada república del listado, así que
  // cualquier estado por-celda (un `onModelDataChanged` o un
  // `Component.onCompleted`) nacería muerto. Con la binding compartida, el
  // círculo que en ESE momento es el activo canta, sea nuevo o veterano.
  //
  // Un pequeño retardo antes de cantar deja que el pill y su contenido asomen
  // primero: el ping durante la entrada (morph + fundido, ~370 ms) se comería
  // con ellos. Sube despacio y baja aún más despacio, para que el ojo registre
  // el pulso sin que parezca un tic. NO es `readonly`: la animación la escribe.
  property real pulseScale: 1
  Timer {
    id: pulseTimer
    interval: 140
    onTriggered: pulseAnim.restart()
  }
  SequentialAnimation on pulseScale {
    id: pulseAnim
    running: false
    NumberAnimation { to: 1.18; duration: 110; easing.type: Easing.OutCubic }
    NumberAnimation { to: 1; duration: 210; easing.type: Easing.OutCubic }
  }
  function pulse(): void {
    pulseTimer.restart()
  }

  // La hilera, centrada: si el pill es más ancho de lo que piden (mínimo de
  // reposo con pocos espacios), el sobrante queda repartido a los lados; el
  // alto sobrante de la cápsula, arriba y abajo de la hilera.
  Row {
    id: cells
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.verticalCenter: parent.verticalCenter
    width: Math.min(parent.width, root.cellsWidth)
    height: parent.height
    spacing: root.gap

    Repeater {
      model: root.items

      delegate: Item {
        id: cell

        required property var modelData

        width: root.cellW
        height: cells.height

        // La app enfocada en ESTE espacio: su `app_id`, para el círculo.
        readonly property string focusApp: root._focusApp(modelData)

        // El círculo, centrado en la celda y en el pill. Es TODO el contenido:
        // el contador vive dentro, en el anillo, así que la celda no apila nada
        // y su alto es el del conjunto círculo + anillo (ver «Compacto a
        // propósito» arriba).
        Item {
          id: circ
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.verticalCenter: parent.verticalCenter
          width: root.dotD
          height: root.dotD
          transformOrigin: Item.Center
          scale: modelData.active ? root.pulseScale : 1

          // Relleno del círculo: tinte de estado y sin borde —el borde lo pinta
          // el anillo-nivel de abajo, arco a arco—.
          Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: modelData.urgent ? Qt.alpha(Theme.danger, 0.16)
              : modelData.active ? Qt.alpha(Settings.accent, 0.30)
              : Qt.alpha(Settings.foreground, 0.08)
          }

          // El icono del tema, centrado. Si el espacio está VACÍO no hay icono:
          // queda solo el anillo con su punto, que en el mapa lee «aquí no hay
          // nada» sin romper la hilera. El icono aparece solo cuando el Image
          // carga (`status === Image.Ready`), y mientras tanto el círculo ya
          // está pintado: sin saltos de layout a mitad del flash.
          Image {
            anchors.centerIn: parent
            width: 12
            height: 12
            fillMode: Image.PreserveAspectFit
            visible: cell.focusApp !== "" && status === Image.Ready
            source: cell.focusApp !== ""
              ? Quickshell.iconPath(cell.focusApp, true) : ""
          }

          // El punto del espacio vacío: 3 px dentro del anillo.
          Rectangle {
            anchors.centerIn: parent
            visible: modelData.windows.length === 0
            width: 3
            height: 3
            radius: 1.5
            color: Qt.alpha(Settings.foreground, 0.30)
          }

          // ── El anillo-nivel, que es el contador ─────────────────────────────
          // El reparto: tantos arcos iguales como ventanas tenga el espacio
          // (`slices`), uno por ventana, con `lineGap` px de aire entre uno y el
          // siguiente y el primer corte a las 12. Una ventana llena la vuelta
          // entera (queda la muesca de las 12); dos, dos mitades enfrentadas;
          // tres, tres tercios; cuatro, los cuatro cuartos de siempre; y así
          // hasta `cap`, porque a partir de ahí ya no se cuentan de un vistazo.
          // El arco va en el color del estado (accent el activo, `Theme.danger`
          // el urgente, gris el resto): así el anillo del activo se lee accent
          // entero, como cuando el aro era liso. Sin ventanas no hay nada que
          // repartir, y queda el contorno tenue de siempre (dice «existe», que
          // es lo que necesita el mapa).
          //
          // El Canvas es más GRANDE que el círculo (`ringD` > `dotD`) y lo
          // desborda a propósito: el anillo va pegado por FUERA del borde, sobre
          // el fondo del pill (ver `ringD`). Desbordar no recorta nada: el
          // círculo no tiene `clip`.
          //
          // Dibujado con Canvas 2D y no con `QtQuick.Shapes`: en esta build de
          // Qt los `ShapePath` salen pixelados y sin antialias en los arcos (ver
          // NotifRing). El Canvas repinta cuando cambia el número de arcos o los
          // colores; con el listado republicándose, cada celda es nueva y pinta
          // al aparecer.
          Canvas {
            id: wsRing
            anchors.centerIn: parent
            width: root.ringD
            height: root.ringD
            antialiasing: true

            // Arcos a pintar: uno por ventana, hasta `cap` (más allá el anillo
            // se queda con esas líneas: ya está lleno).
            readonly property int slices: Math.min(root.cap, modelData.count)

            // Color del arco: el estado del espacio.
            readonly property color sliceColor: modelData.urgent ? Theme.danger
              : modelData.active ? Settings.accent
              : Qt.alpha(Settings.foreground, 0.45)

            // El anillo del espacio VACÍO: un contorno tenue en el color del
            // estado. Los tres van elegidos para que se distinga a la vez del
            // relleno del círculo (con quien comparte borde) y del anillo de un
            // espacio con ventanas, que es lo que hace contable el reparto.
            readonly property color emptyColor: modelData.urgent
                ? Qt.alpha(Theme.danger, 0.25)
              : modelData.active ? Qt.alpha(Settings.accent, 0.25)
              : Qt.alpha(Settings.foreground, 0.20)

            onSlicesChanged: requestPaint()
            onSliceColorChanged: requestPaint()
            onEmptyColorChanged: requestPaint()

            onPaint: {
              var ctx = wsRing.getContext("2d")
              ctx.clearRect(0, 0, wsRing.width, wsRing.height)

              // Radio de la línea central del anillo: por fuera del borde del
              // círculo, que es lo que le da fondo oscuro bajo el trazo.
              var rr = (Math.min(wsRing.width, wsRing.height) - root.ringW) / 2
              if (rr <= 0) return

              var cx = wsRing.width / 2
              var cy = wsRing.height / 2

              ctx.lineWidth = root.ringW
              ctx.lineCap = "butt"

              // Espacio vacío: la vuelta entera, tenue.
              if (wsRing.slices === 0) {
                ctx.beginPath()
                ctx.arc(cx, cy, rr, 0, 2 * Math.PI, false)
                ctx.strokeStyle = wsRing.emptyColor
                ctx.stroke()
                return
              }

              // n arcos iguales que se reparten la vuelta entera, con `lineGap`
              // px de aire a cada lado de cada corte (el primero, a las 12). El
              // hueco va en píxeles, no en grados, para que la separación se vea
              // igual con dos arcos que con ocho; y nunca se come más de medio
              // arco, que con muchos sería un anillo de puntos.
              var n = wsRing.slices
              var step = 2 * Math.PI / n
              var gap = Math.min(step / 2, root.lineGap / rr)
              var a0 = -Math.PI / 2 + gap / 2

              ctx.strokeStyle = wsRing.sliceColor
              for (var i = 0; i < n; i++) {
                ctx.beginPath()
                ctx.arc(cx, cy, rr, a0 + i * step, a0 + i * step + step - gap, false)
                ctx.stroke()
              }
            }
          }
        }

        // Clic = ir a ese espacio (por `idx`, ver `Workspaces.focus`). El
        // aviso está puesto sobre el pill, así que el círculo es su propia
        // zona clicable (toda la celda, para no exigir puntería fina).
        MouseArea {
          id: area
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: Workspaces.focus(modelData.idx)
        }
      }
    }
  }
}