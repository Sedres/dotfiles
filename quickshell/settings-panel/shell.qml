import Quickshell
import Quickshell.Io
import QtQuick

import qs.services
import qs.components
import qs.components.controls

// =============================================================================
// Panel de configuración de niri y de la shell. Ventana NORMAL de niri
// (toplevel tiled), no un overlay: se coloca en el layout al abrirla.
//
// Estructura: DOS APARTADOS desplegables y excluyentes (services/ConfigPanel.qml) —
//   niri  → ~/.config/niri/conf.d/*.kdl, recargado en vivo
//   Shell → ~/.config/quickshell/shell/config/settings.json, escrito por el
//           IPC de la shell para que se aplique sin recargarla
// Cada apartado tiene sus secciones; a la derecha, solo la sección elegida.
//
// La barra lateral lleva BUSCADOR. Con los dos mundos y veinte secciones es la
// forma rápida de llegar a un ajuste sin recorrer la lista.
//
// ── Cómo se reparte una sección ─────────────────────────────────────────────
//
// Primero las TARJETAS DE GRUPO, en el orden de `ConfigPanel.clusters`: los
// ajustes que de verdad van juntos, cada conjunto bajo su título. Después, las
// filas sueltas: los interruptores, los desplegables, los colores, los campos
// y los numéricos que no van con nadie.
//
// Ojo: estar en un grupo NO significa llevar deslizador. La tabla lo dice
// aparte, y hay grupos sin ninguno —el borde de la ventana, el menú de energía—
// donde la tarjeta agrupa pero los números se escriben.
//
// No se mezcla: una tarjeta de grupo con sus pares pegados, y luego todo lo
// demás en la lista. Intercalar los sueltos entre los grupos rompía la lectura
// de "esto son cuatro números que se mueven juntos", que es justo lo que la
// tarjeta viene a decir.
//
// ── El raíl que hubo antes ──────────────────────────────────────────────────
// Alongsideaba 280 px con el `.kdl` crudo de la sección y una vista previa del
// ajuste. Se quitó por dos razones que se midieron: 280 px son el 28% de los
// 1000 que da niri, y con el raíl la columna de las filas se quedaba en 362 px,
// donde «Sombra: propagación» ya no cabía en una línea. Sin raíl, la etiqueta
// tiene 674 px.
//
// La vista previa se fue con él, y eso SÍ es una pérdida: ya no se ve el
// anillo de foco ni el desenfoque mientras se tocan. Los dos ficheros siguen
// en el git por si se quiere recuperar la idea, y el botón «Abrir carpeta» del
// pie sigue llevando al archivo donde vive el ajuste.
//
// Los valores salen de `Panel`, que reparte entre NiriConfig y ShellConfig; este
// archivo no sabe de qué mundo viene cada fila, y por eso no repite el dispatch
// en cada vista.
// =============================================================================
ShellRoot {
  id: root

  property bool open: false

  // Sección inicial: la primera de niri. Se fija al construir (y no como
  // constante en el `property`) para que siga siendo válida aunque el nav se
  // recargue; el estado vacío de abajo es la red de seguridad para cuando ni
  // así haya sección.
  property string currentSection: ""
  readonly property bool compactConnectivity:
    ["shell-wifi", "shell-bluetooth", "shell-wired", "shell-vpn"]
      .indexOf(root.currentSection) >= 0

  Component.onCompleted: {
    if (root.currentSection === "") {
      var secs = ConfigPanel.visibleSections(ConfigPanel.openGroup !== "" ? ConfigPanel.openGroup : "niri")
      if (secs.length > 0) root.currentSection = secs[0].id
    }
  }

  // Si la sección actual desaparece (una búsqueda que ya no casa, un nav
  // recargado), se salta a la primera visible del apartado abierto en vez de
  // dejar la página en blanco.
  //
  // Y también cuando la sección SIGUE existiendo pero se quede sin filas, que es
  // el caso que faltaba: buscabas «borde», la barra lateral se queda con
  // «Decoración (5)» y la página, que seguía en Capturas, decía «Nada coincide
  // aquí». El panel te decía dónde estaba lo que buscabas y a la vez te decía
  // que no estaba, y resolverlo exigía clicar en la lista.
  //
  // El orden de preferencia es: la sección actual si le queda algo → la primera
  // con filas del apartado abierto → la primera del otro apartado. Con eso, una
  // búsqueda que no casa en el mundo abierto salta al otro, y una que no casa en
  // ninguno se queda con el estado vacío, que es lo que tiene que decir.
  // ¿Hay algún filtro puesto? Lo consulta el estado vacío, que tiene que
  // ofrecer la salida: sin esto, un «Nada coincide aquí» sin forma de quitar la
  // búsqueda es un callejón.
  readonly property bool pageFiltered: ConfigPanel.searching || ConfigPanel.onlyModified

  // ¿La sección actual es el editor de atajos? Es el único apartado cuyo
  // contenido NO son ajustes con valor: lo pinta `BindsEditor`, y ni la lista de
  // filas, ni el contador de ajustes, ni el estado vacío pintan nada aquí.
  //
  // Se pregunta por `world`, y no por el id, para que el día que haya otra
  // sección así no haya que tocar esto.
  readonly property bool bindsSection: {
    var sec = ConfigPanel.sectionById(root.currentSection)
    return sec !== null && sec !== undefined && sec.world === "binds"
  }

  // ══════════════════════════════════════════════════════════════════════════
  // LO QUE SOBRESALEN LAS ACCIONES DE LA CABECERA
  // ══════════════════════════════════════════════════════════════════════════
  //
  // El chip de «Cambiados» y el ✕ miden 40, como todos los controles del panel, y
  // van alineados con la LÍNEA DEL TÍTULO, que es lo correcto para que no se lean
  // como parte del texto. Pero una línea de texto de 22 px mide unos 28, así que
  // centrar un control de 40 en ella lo saca (40 − 28) / 2 ≈ 6 px por ARRIBA.
  //
  // Y esos 6 px salían del margen: el `pageMargin` de 24 se lo comían y el chip
  // acababa a 15 px del borde de la ventana, con el doble de aire por debajo. De
  // ahí que «pegado arriba» sin que nada estuviera mal puesto: la geometría era la
  // del token, pero el token está pensado para el texto y el control es más alto.
  //
  // Se mide en vez de escribir un 6, porque depende de dos cosas que pueden
  // cambiar: el alto de la línea del título y el de los controles. Y va con
  // `Math.max` a propósito: si algún día el título crece —una fuente mayor, dos
  // líneas— el sobrante es cero, porque en ese caso es el texto lo que manda y el
  // control cabe dentro. Ponerlo fijo dejaría un margen fantasma en ese caso.
  readonly property int headOverhang: Math.max(0, (40 - headTitle.implicitHeight) / 2)

  function ensureValid(): void {
    // Sin apartado elegido se mira el primero de la lista, no uno escrito aquí:
    // duplicar el nombre es la forma de que se queden desincronizados.
    var g = ConfigPanel.openGroup !== ""
      ? ConfigPanel.openGroup
      : (ConfigPanel.groups.length > 0 ? ConfigPanel.groups[0].id : "")
    var secs = ConfigPanel.visibleSections(g)

    // El editor de atajos no cuenta «ajustes» (no tiene filas de `clave valor`),
    // así que no se puede juzgar por `visibleDefs`: hay que preguntar por su
    // `world`, que es lo que hace `bindsSection`.
    //
    // Pero se calcula AQUÍ y no se lee la readonly `bindsSection`: `ensureValid`
    // corre en el MISMO instante del cambio de sección, y en ese punto la
    // binding de `bindsSection` todavía devuelve el valor viejo —false—, con lo
    // que «Atajos del teclado» se rebotaba acto seguido a la primera sección del
    // apartado y era imposible abrirla, ni con el ratón ni por IPC.
    var sec = ConfigPanel.sectionById(root.currentSection)
    var esAtajos = sec !== null && sec !== undefined && sec.world === "binds"
    if (sec && (esAtajos || ConfigPanel.visibleDefs(root.currentSection).length > 0)) return
    if (secs.length > 0) { root.currentSection = secs[0].id; return }

    for (var i = 0; i < ConfigPanel.groups.length; i++) {
      var otras = ConfigPanel.visibleSections(ConfigPanel.groups[i].id)
      if (otras.length > 0) { root.currentSection = otras[0].id; return }
    }
    if (!ConfigPanel.sectionById(root.currentSection)) root.currentSection = "__none__"
  }

  onCurrentSectionChanged: root.ensureValid()
  Connections {
    target: ConfigPanel
    function onQueryChanged(): void { root.ensureValid() }

    // Al cambiar de apartado se salta a su primera sección si la actual era del
    // otro. Sin esto, abrir "Shell" desde niri dejaba la página de "Distribución"
    // al lado de la lista de la Shell: la sección no salía ni resaltada en el
    // nav, así que parecía un panel roto y no un salto de apartado.
    function onOpenGroupChanged(): void {
      var g = ConfigPanel.openGroup
      if (g === "") return
      var secs = ConfigPanel.visibleSections(g)
      if (secs.length === 0) return
      for (var i = 0; i < secs.length; i++) {
        if (secs[i].id === root.currentSection) return
      }
      root.currentSection = secs[0].id
    }
  }

  // Ventana NORMAL de niri, no una superficie flotante. Se llegó aquí después
  // de probar lo otro: al hacerla `PanelWindow` para que encogiera al
  // contenido, `implicitHeight` pasó a mandar de verdad y la ventana saltaba
  // con cada pulsación del buscador. Como toplevel, el tamaño lo decide niri y
  // NO CAMBIA mientras usas el panel.
  //
  // El ancho es lo que se PIDE, y niri puede dar más, que es lo que hacía
  // bien. Lo que ya no hace falta es el presupuesto del raíl: 300 de barra
  // lateral + 640 de filas + 48 de márgenes + los 314 del raíl eran 1302, y
  // ahora son 988. Pide 1240: la barra lateral se queda en 320 de los 320
  // pedidos y las filas se llevan el resto, que es lo que se quería al quitar
  // el raíl.
  FloatingWindow {
    id: win
    visible: root.open
    title: Lang.tr("head.fallback")
    color: "transparent"

    implicitWidth: 1240
    implicitHeight: 680
    // 880 es el mínimo de verdad y sale de la medida: por debajo la etiqueta de
    // las filas se queda con menos de 200 px, que es pasar a tres líneas en casi
    // todos los ajustes.
    minimumSize: Qt.size(880, 540)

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

      // ── La superficie, con esquinas redondeadas ─────────────────────────
      // Para que se vean hace falta que la ventana sea TRANSPARENTE en las
      // esquinas (`win.color` es "transparent" y la superficie va con alfa), y
      // que nada se escape de aquí: por eso la tarjeta lleva `clip`. Sin el
      // `clip` el `clip` de los hijos se recorta contra el rectángulo entero y
      // las esquinas se veían a cuadros.
      //
      // ── El radio de la ventana es el de niri, no uno del panel ────────────
      //
      // Aquí estaba `Theme.radiusXxl` (28), y con eso las esquinas NO cuadraban:
      // en `conf.d/window-rules.kdl` hay una regla sin `match` que se aplica a
      // TODAS las ventanas y pone `geometry-corner-radius 14` con
      // `clip-to-geometry true`. O sea que niri recorta la ventana a 14 y el
      // panel pintaba su relleno a 28: los dos redondeos superpuestos, y en las
      // cuatro esquinas se veía el recorte de niri sobre una esquina que ya no
      // estaba.
      //
      // La solución es que el panel lea su PROPIO ajuste, que es el que escribe
      // en `geometry-corner-radius`: si la ventana del panel se comporta como
      // cualquier otra, tiene que redondearse como cualquier otra, y entonces
      // no hay dos medidas que puedan descuadrarse. Mueve el deslizador de
      // «Redondeo de ventanas» y esta ventana se mueve con él; ponlo a 0 y
      // sale acuadrada, como sale cualquier ventana.
      //
      // El 28 de `radiusXxl` no se pierde: es el que siguen usando las tarjetas
      // de grupo de dentro, que SÍ son piezas del panel y no las recorta nadie.
      //
      // Y si el valor todavía no ha llegado —el panel arranca antes que la
      // lectura del .kdl—, el radio es 0 y no `radiusXxl`. Con 0 el recorte lo
      // pone entero niri y la ventana se ve igual de redondeada; con 28 se ve
      // durante un instante la esquina doble, que es justo lo que se acaba de
      // arreglar.
      readonly property int ownCorner: {
        var v = Number(ConfigPanel.valueOf("windowCornerRadius"))
        if (isNaN(v) || v < 0) return 0
        return Math.min(48, Math.round(v))
      }

      //
      // El suelo de debajo es el MISMO color con alfa forzado a 1, para que un
      // fondo translúcido —y se puede poner desde este mismo panel— se vea por
      // dentro de la ventana pero nunca a través del borde.
      Rectangle {
        id: shell
        anchors.fill: parent
        radius: ui.ownCorner
        color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 1)

        Rectangle {
          id: card
          anchors.fill: parent
          radius: parent.radius
          color: Theme.background
          clip: true

          // Filete de 1 px. Flotando sobre el escritorio no hay nada que
          // delimite la ventana: sin él, con un fondo muy oscuro o muy claro,
          // el panel se fundía con lo que hubiera detrás.
          Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.color: Theme.outlineColor(Theme.outlineVariant)
            border.width: Theme.hairline
          }

          Row {
            anchors.fill: parent

            // ══ Barra lateral ══════════════════════════════════════════════
            Rectangle {
              id: sidebar
              width: Theme.sidebarWidth
              height: parent.height
              // `surfaceContainerLow`, el nivel más bajo de la escala: la barra
              // va POR DEBAJO de las tarjetas, no al mismo nivel. Antes estaba
              // a 0.035, un número que no era de ningún sitio.
              color: Theme.surface(Theme.sLow)

              // ── Buscador ─────────────────────────────────────────────────
              // Barra de búsqueda de Material: 56 px de alto, píldora, y la
              // lupa dentro. Antes eran 38 px de alto, que es un campo de
              // formulario, no una barra de búsqueda.
              Item {
                id: search
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: Theme.pageMargin
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                height: 56

                Rectangle {
                  anchors.fill: parent
                  radius: Theme.pill(height)
                  color: Theme.surface(Theme.sHigh)
                  border.color: searchInput.activeFocus
                    ? Theme.accent : Qt.alpha(Theme.foreground, Theme.outlineVariant)
                  border.width: searchInput.activeFocus ? 2 : Theme.hairline
                  Behavior on color { ColorAnimation { duration: Theme.motionShort } }
                  Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }
                  Behavior on border.width { NumberAnimation { duration: Theme.motionShort } }
                }

                Icon {
                  anchors.left: parent.left
                  anchors.leftMargin: 18
                  anchors.verticalCenter: parent.verticalCenter
                  kind: "magnifying-glass"
                  size: 20
                  color: searchInput.activeFocus ? Theme.accent
                                                 : Qt.alpha(Theme.muted, 0.95)
                  Behavior on color { ColorAnimation { duration: Theme.motionShort } }
                }

                TextInput {
                  id: searchInput
                  anchors.left: parent.left
                  anchors.leftMargin: 48
                  anchors.right: clearBtn.left
                  anchors.rightMargin: 8
                  anchors.verticalCenter: parent.verticalCenter
                  color: Theme.foreground
                  selectionColor: Qt.alpha(Theme.accent, 0.4)
                  selectedTextColor: Theme.foreground
                  font.pixelSize: Theme.tBodyL
                  clip: true
                  text: ConfigPanel.query
                  onTextChanged: ConfigPanel.query = text

                  Keys.onEscapePressed: {
                    // Escape en el buscador: primero limpia, y si ya estaba
                    // vacío, lo devuelve al panel (que lo cierra).
                    if (text !== "") { text = ""; ConfigPanel.query = "" }
                    else root.open = false
                  }
                }

                // ✕ para limpiar, solo si hay algo escrito.
                Rectangle {
                  id: clearBtn
                  anchors.right: parent.right
                  anchors.rightMargin: 10
                  anchors.verticalCenter: parent.verticalCenter
                  width: 36
                  height: 36
                  radius: Theme.pill(width)
                  visible: ConfigPanel.searching
                  color: clearArea.containsMouse ? Theme.surface(Theme.sHighest) : "transparent"
                  Behavior on color { ColorAnimation { duration: Theme.motionShort } }

                  Icon {
                    anchors.centerIn: parent
                    kind: "x"
                    size: 14
                    color: Qt.alpha(Theme.foreground, 0.9)
                  }

                  MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      searchInput.text = ""
                      ConfigPanel.query = ""
                    }
                  }
                }
              }

              // ── Apartados (los dos, en acordeón) ────────────────────────
              Flickable {
                id: nav
                anchors.top: search.bottom
                anchors.topMargin: 12
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: footer.top
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                contentWidth: width
                contentHeight: navCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                  id: navCol
                  width: nav.width
                  spacing: 8

                  Repeater {
                    model: ConfigPanel.groups

                    delegate: NavGroup {
                      required property var modelData
                      width: navCol.width
                      groupId: modelData.id
                      title: modelData.title
                      icon: modelData.icon
                      currentSection: root.currentSection
                      onSectionSelected: (id) => root.currentSection = id
                    }
                  }

                  // Aviso de búsqueda sin resultados: sin esto la lista queda
                  // vacía y parece que el buscador está roto.
                  Text {
                    width: parent.width
                    visible: ConfigPanel.searching && ConfigPanel.groups.every(function(g) {
                      return ConfigPanel.visibleSections(g.id).length === 0
                    })
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    text: Lang.trf("search.none", { q: ConfigPanel.query })
                    color: Qt.alpha(Theme.muted, 0.9)
                    font.pixelSize: Theme.tBodyM
                  }
                }
              }

              // ── Pie: qué pasa con los cambios, y las dos acciones ─────────
              //
              // Un `Item` de ALTO FIJO y no un `Column` anclado al borde de
              // abajo. Con el `Column` los botones se quedaban sin pintar: un
              // `Column` al que solo se le ancla `bottom` se coloca con su
              // `implicitHeight`, y los hijos se reparten desde arriba, así que
              // el alto lo marcaba el contenido —y si un botón no llega a
              // crearse, el hueco entero se desplaza y el resto del pie se va
              // con él. Con alto fijo, cada hijo tiene su sitio por declaración
              // y no por suma.
              Item {
                id: footer
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                anchors.bottomMargin: 20
                // 18 del estado + 14 de aire + 40 de los botones.
                height: 72

                // ══ Qué pasa con los cambios ══════════════════════════════
                //
                // La pregunta que salió de este pie: «¿Guardar o aplicar?».
                // Aquí NO HAY NADA QUE APLICAR — cada cambio se escribe en el
                // archivo en el momento y niri recarga solo — y esa línea lo dice
                // sin que haya que apretar nada para saberlo.
                Row {
                  id: statusRow
                  anchors.top: parent.top
                  anchors.left: parent.left
                  spacing: 8

                  Icon {
                    width: 16
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    // El ✓ se pone en acento cuando hay cambios: «guardados»,
                    // no «pendientes».
                    kind: "check-circle"
                    size: 16
                    color: ConfigPanel.modifiedTotal() > 0
                      ? Theme.accent : Qt.alpha(Theme.muted, 0.75)
                  }

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ConfigPanel.modifiedTotal() === 0
                      ? Lang.tr("foot.autosave")
                      : ConfigPanel.modifiedTotal() === 1
                        ? Lang.tr("foot.saved1")
                        : Lang.trf("foot.savedN", { n: ConfigPanel.modifiedTotal() })
                    color: ConfigPanel.modifiedTotal() > 0
                      ? Qt.alpha(Theme.accent, 0.95) : Qt.alpha(Theme.muted, 0.9)
                    font.pixelSize: Theme.tBodyM
                    font.weight: ConfigPanel.modifiedTotal() > 0 ? Font.DemiBold : Font.Normal
                    Behavior on color { ColorAnimation { duration: Theme.motionMed } }
                  }
                }

                // ══ Las dos acciones ═══════════════════════════════════════
                //
                // «Deshacer» es la única que aplica cambios, y por eso es la
                // única `filled`. Cuando eran tres y todas del mismo peso, en un
                // pie donde «todo se guarda solo» eso confundía: parecía que
                // había que darle a «Deshacer» para que el cambio contara.
                //
                // ── Por qué no está «Releer» ────────────────────────────────
                //
                // Estaba aquí por una sola cosa, y no era releer: era volver a
                // tomar la foto de valores. Los valores YA se releían solos —el
                // panel vigila los cuatro .kdl y se resincroniza—, así que el
                // botón solo servía para que una edición hecha a mano con el
                // panel abierto no cuenta como «cambio tuyo» y la flecha de
                // vuelta no la borrara.
                //
                // Eso ahora pasa SOLO. `NiriConfig` distingue su recarga de
                // archivo ajeno de la que confirma una escritura del panel, y en
                // el primer caso `ConfigPanel` vuelve a tomar la foto por su
                // cuenta (`onExternalChange`). Se quitó el botón porque su
                // trabajo se hace sin preguntar, no porque se hubiera quitado
                // la protección: esa sigue, y ahora es automática.
                Row {
                  id: footerBtns
                  anchors.bottom: parent.bottom
                  anchors.left: parent.left
                  spacing: 8

                  TextButton {
                    text: Lang.tr("foot.openFolder")
                    variant: "text"
                    color: Qt.alpha(Theme.muted, 0.95)
                    onClicked: {
                      // Por SECCIÓN y no por apartado: desde que los apartados se
                      // cortan por tarea, el apartado ya no dice de qué archivo
                      // sale el ajuste. Un apartado entero no tiene un solo
                      // archivo detrás —«Apariencia» junta el JSON de la shell
                      // con los .kdl de niri—, así que la carpeta que se abre es
                      // la de donde vive lo que estás leyendo ahora mismo.
                      var sec = ConfigPanel.sectionById(root.currentSection)
                      var p = (sec && sec.world === "shell")
                        ? ShellConfig.settingsFile : NiriConfig.niriDir
                      Quickshell.execDetached(["xdg-open", p])
                    }
                  }

                  // «Descartar» → «Deshacer». «Descartar» suena a tirar los
                  // cambios sin más; «Deshacer N» dice exactamente qué pasa:
                  // vuelve N ajustes al valor con el que abriste el panel.
                  TextButton {
                    text: ConfigPanel.modifiedTotal() > 0
                      ? Lang.trf("foot.undoN", { n: ConfigPanel.modifiedTotal() }) : Lang.tr("foot.undo")
                    variant: "filled"
                    enabled: ConfigPanel.modifiedTotal() > 0
                    onClicked: {
                      for (var g = 0; g < ConfigPanel.groups.length; g++) {
                        var secs = ConfigPanel.visibleSections(ConfigPanel.groups[g].id)
                        for (var i = 0; i < secs.length; i++)
                          ConfigPanel.restoreSection(secs[i].id)
                      }
                    }
                  }
                }
              }
            }

            // ══ Contenido ═════════════════════════════════════════════════
            Item {
              id: content
              width: parent.width - sidebar.width
              height: parent.height

              // ── Cabecera de la página ───────────────────────────────────
              Item {
                id: contentHead
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                // El alto se MIDE en vez de ser un 96 escrito a mano, porque
                // son las tres líneas las que deciden cuánto ocupa la cabecera:
                // 24 de aire arriba —el mismo `pageMargin` que deja el buscador
                // de la barra lateral, para que las dos columnas empiecen a la
                // misma distancia del borde—, lo que mida el bloque de texto, y
                // el aire que precede a la primera tarjeta.
                //
                // Con un alto fijo el bloque se salía de la cabecera por abajo y
                // el contador acababa a 4 px de la primera tarjeta: por eso
                // parecía pegado a la descripción, aunque el hueco del
                // `Flickable` fueran 20.
                // El `headOverhang` va aquí también y no solo en el margen: si el
                // alto no lo reserva, el bloque de texto se sale por abajo y el
                // contador acaba encima de la primera tarjeta, que es el fallo que
                // ya se arregló una vez por medir en vez de escribir un 96.
                height: Theme.pageMargin + root.headOverhang
                      + headCol.implicitHeight + Theme.headGap

                // El bloque de texto es la `Column` DIRECTAMENTE, sin un `Item`
                // envolvente. Ese envoltorio no tenía alto —no se lo daba
                // nadie—, así que medía 0, y su `verticalCenter` ponía su
                // borde superior en el centro de la cabecera; la `Column`, que
                // no lleva `y`, se dibujaba desde ahí hacia abajo. El bloque
                // entero colgaba 28 px por debajo de donde debía, y lo que se
                // veía era el contador encima de la primera tarjeta.
                Column {
                  id: headCol
                  anchors.left: parent.left
                  anchors.leftMargin: Theme.pageMargin
                  anchors.right: headActions.left
                  anchors.rightMargin: 16
                  // Anclada ARRIBA y no centrada: la cabecera se mide como
                  // 24 + texto + 20, así que el texto tiene que empezar donde
                  // empieza ese 24. Centrándola, el aire de arriba y el de abajo
                  // salen de la resta (44 + alto) / 2 y dejan de ser los 24 y
                  // los 20 que dicen los tokens.
                  anchors.top: parent.top
                  // Con el `headOverhang` añadido: el aire de arriba lo necesitan
                  // las acciones de 40, que cuelgan por encima de la línea. Sin
                  // esto el texto respeta el token y el control no.
                  anchors.topMargin: Theme.pageMargin + root.headOverhang
                  spacing: Theme.labelGap

                    Text {
                      id: headTitle
                      width: parent.width
                      text: {
                        if (root.currentSection === "__none__" || !ConfigPanel.sectionById(root.currentSection))
                          return Lang.tr("head.fallback")
                        return ConfigPanel.sectionById(root.currentSection).title
                      }
                      color: Theme.foreground
                      // 22 = titleLarge de Material. Antes 16, que en un panel
                      // de 1000 px de alto se perdía: la página no decía en qué
                      // estabas sin leer el raíl.
                      font.pixelSize: Theme.tTitleL
                      font.weight: Font.DemiBold
                      elide: Text.ElideRight
                    }

                    // Descripción de la sección + de dónde viene. Con dos mundos
                    // mezclados, decir solo «Cambios en vivo» no bastaba para
                    // saber si se estaba tocando niri o la shell.
                    //
                    // Y esto es justo donde se nota que el apartado y el mundo
                    // son dos cosas: en «Apariencia», «Colores» se guarda en el
                    // JSON de la shell y «Bordes de ventana» en layout.kdl de
                    // niri. La línea lo dice de cada una, que es lo que evita
                    // buscar el valor en el archivo equivocado.
                    Text {
                      width: parent.width
                      text: {
                        if (!ConfigPanel.sectionById(root.currentSection)) return ""
                        var sec = ConfigPanel.sectionById(root.currentSection)
                        var org
                        if (sec.world === "binds")
                          org = Lang.tr("head.org.binds")
                        else if (sec.world === "shell")
                          org = Lang.tr("head.org.shell")
                        else
                          org = ConfigPanel.fileOf(root.currentSection)
                             ? Lang.trf("head.org.niriFile", { f: ConfigPanel.fileOf(root.currentSection) })
                             : Lang.tr("head.org.niri")
                        return sec.desc ? sec.desc + " · " + org : org
                      }
                      color: Qt.alpha(Theme.muted, 0.9)
                      font.pixelSize: Theme.tBodyM
                      elide: Text.ElideRight
                    }

                    // Cuántas filas se ven ahora, de cuántas hay, y cuántas están
                    // tocadas. Con el filtro puesto, sin esto no se sabría si
                    // «vacío» significa que no hay nada o que el filtro tapó todo.
                    Text {
                      width: parent.width
                      visible: ConfigPanel.sectionById(root.currentSection) !== null
                      text: {
                        if (!ConfigPanel.sectionById(root.currentSection)) return ""
                        // El editor de atajos no cuenta «ajustes»: cuenta atajos,
                        // que es lo que hay. Sin esto diría «0 ajustes» con 100
                        // atajos en pantalla.
                        if (root.bindsSection) {
                          var n = BindsConfig.binds.length
                          return n + " " + (n === 1 ? Lang.tr("head.bind1") : Lang.tr("head.bindN"))
                        }
                        var total = ConfigPanel.defsOf(root.currentSection).length
                        var shown = ConfigPanel.visibleDefs(root.currentSection).length
                        var mod = ConfigPanel.modifiedIn(root.currentSection)
                        var s = shown === total
                          ? shown + " " + (shown === 1 ? Lang.tr("head.set1") : Lang.tr("head.setN"))
                          : shown + " " + Lang.tr("head.of") + " " + total
                        return mod > 0 ? s + " · " + mod + " " + (mod === 1 ? Lang.tr("head.mod1") : Lang.tr("head.modN")) : s
                      }
                      color: Qt.alpha(Theme.muted, 0.7)
                      font.pixelSize: Theme.tLabelM
                      elide: Text.ElideRight
                    }
                }

                // Acciones de la cabecera: el filtro de cambiados y el ✕.
                //
                // Se alinean con la LÍNEA DEL TÍTULO y no con el centro de la
                // cabecera. Centradas sobre las tres líneas, el chip y el ✕
                // quedaban a la altura de la descripción y del contador, que es
                // donde se lee como si fueran parte del texto y no como
                // acciones de la página.
                //
                // Y aquí hay que decirlo, porque es la razón de que esto esté
                // escrito a mano y no con un anclaje: se probaba con
                // `anchors.verticalCenter: headTitle.verticalCenter` y NO
                // FUNCIONA. `headTitle` vive dentro de `headCol`, que es hermano
                // de este `Row`, así que para el anclaje es un SOBRINO, y QML solo
                // admite padre o hermano: rechaza el anclaje, avisa por el log
                // («Cannot anchor to an item that isn't a parent or sibling») y
                // deja el `Row` en su y=0.
                //
                // O sea que el chip y el ✕ estaban pegados al borde de arriba de la
                // ventana desde siempre, y el comentario de arriba describía una
                // intención que nunca llegó a estar. El aviso está en el log desde
                // hace tiempo y en una ventana que se mira por encima, así que
                // nadie lo leyó: es el fallo más callado que he encontrado aquí, y
                // no se ve ni buscando el chip ni midiendo el texto.
                //
                // La cuenta es la misma que haría el anclaje roto: el `pageMargin`
                // del bloque, más el `headOverhang` que cuelgan las acciones por
                // encima de la línea, más media línea del título, menos media
                // altura del control.
                Row {
                  id: headActions
                  anchors.right: parent.right
                  anchors.rightMargin: Theme.pageMargin
                  y: Theme.pageMargin + root.headOverhang
                     + headTitle.implicitHeight / 2 - height / 2
                  spacing: 8

                  // Chip del filtro, con el icono de embudo en vez del punto de
                  // 6 px que tenía: un punto no se distingue de un separador ni
                  // de un adorno, y con un glifo el chip se lee solo.
                  Rectangle {
                    id: modChip
                    width: modChipTxt.implicitWidth + 54
                    height: 40
                    radius: Theme.pill(height)
                    anchors.verticalCenter: parent.verticalCenter
                    // El filtro «solo cambiados» no significa nada en el editor de
                    // atajos (sus binds no tienen «valor de inicio» que restaurar),
                    // así que el chip no se ofrece ahí.
                    visible: !root.bindsSection
                    color: ConfigPanel.onlyModified
                      ? Theme.accentSoft
                      : (chipArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent")
                    border.color: ConfigPanel.onlyModified
                      ? "transparent"
                      : Qt.alpha(Theme.foreground, chipArea.containsMouse
                          ? Theme.outline : Theme.outlineVariant)
                    border.width: Theme.hairline
                    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }

                    Icon {
                      id: chipIcon
                      x: 16
                      anchors.verticalCenter: parent.verticalCenter
                      kind: "funnel"
                      size: 16
                      color: ConfigPanel.onlyModified ? Theme.accent
                                                      : Qt.alpha(Theme.muted, 0.95)
                    }

                    Text {
                      id: modChipTxt
                      anchors.left: chipIcon.right
                      anchors.leftMargin: 8
                      anchors.verticalCenter: parent.verticalCenter
                      text: ConfigPanel.modifiedTotal() > 0
                        ? Lang.trf("chip.modifiedN", { n: ConfigPanel.modifiedTotal() }) : Lang.tr("chip.modified")
                      color: ConfigPanel.onlyModified
                        ? Theme.accent : Qt.alpha(Theme.muted, 0.95)
                      font.pixelSize: Theme.tLabelL
                      font.weight: ConfigPanel.onlyModified ? Font.DemiBold : Font.Normal
                    }

                    MouseArea {
                      id: chipArea
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        ConfigPanel.onlyModified = !ConfigPanel.onlyModified
                        root.ensureValid()
                      }
                    }
                  }

                  Rectangle {
                    id: closeBtn
                    width: Theme.touchTarget
                    height: Theme.touchTarget
                    radius: Theme.pill(width)
                    anchors.verticalCenter: parent.verticalCenter
                    color: closeArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent"
                    border.color: closeArea.containsMouse
                      ? Theme.outlineColor(Theme.outline) : "transparent"
                    border.width: Theme.hairline
                    Behavior on color { ColorAnimation { duration: Theme.motionShort } }

                    Icon {
                      anchors.centerIn: parent
                      kind: "x"
                      size: 15
                      color: Qt.alpha(Theme.foreground, closeArea.containsMouse ? 1 : 0.85)
                    }

                    MouseArea {
                      id: closeArea
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.open = false
                    }
                  }
                }
              }

              // ── La página: tarjetas de grupo y filas sueltas ────────────
              Item {
                id: page
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: contentHead.bottom
                anchors.bottom: parent.bottom

                Flickable {
                  id: scroll
                  anchors.fill: parent
                  anchors.leftMargin: Theme.pageMargin
                  anchors.rightMargin: Theme.pageMargin
                  anchors.topMargin: root.compactConnectivity ? 12 : Theme.headGap
                  // El aviso de error se pinta ENCIMA, en el borde de abajo. Con
                  // un margen fijo se comía la última fila justo cuando hay un
                  // error, que es el momento en que menos te importa no leer la
                  // fila. Con el aviso visible, las filas terminan por encima.
                  anchors.bottomMargin: errBar.visible ? 24 + errBar.height + 12 : 20
                  contentWidth: width
                  contentHeight: rowsCol.implicitHeight
                  clip: true
                  boundsBehavior: Flickable.StopAtBounds

                  Column {
                    id: rowsCol
                    // Se estira a lo que da la página —los 24 de margen del
                    // `Flickable` son el aire que se deja— y solo se frena en
                    // `Theme.rowMaxWidth`, que está calculado para que la
                    // etiqueta siga cerca de su control en una ventana ancha.
                    //
                    // Antes se quedaba en 760 fijos, y con la ventana que da
                    // niri (1422) eso eran 147 de vacío a cada lado: las
                    // tarjetas parecían una columna centrada en la página en vez
                    // de ser el contenido de la página. Estirada, la tarjeta
                    // ocupa los 1054 disponibles y el deslizador de las
                    // parejas, que se ancla a los dos lados, gana los 294 que
                    // sobraban.
                    width: Math.min(scroll.width, Theme.rowMaxWidth)
                    // Solo hay algo que centrar si el techo de 1080 ha mordido en
                    // una ventana ancha; en la habitual da igual.
                    x: Math.max(0, (scroll.contentWidth - width) / 2)
                    spacing: root.compactConnectivity ? 8 : Theme.cardGap

                    // ══ 1) Las tarjetas de los ajustes acoplados ════════════
                    // Su propia `Column` y no Repeater sueltos en la de fuera: el
                    // `spacing` de la columna madre es de 12 (el hueco entre
                    // TARJETAS) y con las filas sueltas dentro, cada fila suelta
                    // quedaba a 12 de la anterior, que es el aire de una tarjeta
                    // entre dos líneas de una lista. Dentro de su columna van a 2.
                    //
                    // `bindsSection` las esconde: el editor de atajos las
                    // sustituye un poco más abajo, y las dos columnas no pintan
                    // nada ahí (el mundo "binds" no entrega filas).
                    Column {
                      width: parent.width
                      spacing: root.compactConnectivity ? 8 : Theme.cardGap
                      visible: !root.bindsSection

                      Repeater {
                        model: ConfigPanel.clustersOf(root.currentSection)

                        delegate: SettingGroup {
                          // SIN `required property var modelData` aquí: SettingGroup
                          // ya lo declara, y volver a declararlo en el delegate
                          // deja una propiedad required que el Repeater no rellena
                          // («Required property modelData was not initialized») y
                          // el delegate no se crea. El Repeater inyecta el
                          // modelData del componente, no el del delegate.
                          width: parent.width
                        }
                      }
                    }


                    // ══ 2) Todo lo demás, fila suelta ═══════════════════════
                    // Los sueltos van DEBAJO de los grupos, y no intercalados: un
                    // interruptor entre dos tarjetas de grupo parte la lectura
                    // de «estos cuatro números van juntos» en dos.
                    Column {
                      width: parent.width
                      // `Theme.rowGap`, y no un 2: es una lista y tiene que
                      // leerse como filas separadas. A 2 px, con la superficie
                      // de cada fila al 0,07, no se distinguía dónde terminaba
                      // una y empezaba la siguiente.
                      spacing: Theme.rowGap
                      visible: !root.bindsSection


                      Repeater {
                        model: ConfigPanel.looseOf(root.currentSection)

                        delegate: SettingRow {
                          // Lo mismo: `modelData` lo declara SettingRow.
                          width: parent.width
                        }
                      }

                    }

                    // ══ 3) El editor de atajos ═════════════════════════════
                    // Solo vive aquí el mundo "binds": el apartado de Atajos no
                    // es una lista de ajustes, y pintarlo con el motor genérico
                    // habría sido forzarlo. Su contenido lo trae BindsConfig
                    // (via el script `niri-binds.py`), no ConfigPanel.
                    BindsEditor {
                      width: parent.width
                      visible: root.bindsSection
                    }
                  }
                }

                // ── Aviso de escritura fallida ─────────────────────────────
                // Sin esto, un cambio que niri-set.py rechaza (clave que no
                // existe, bloque renombrado) dejaba la fila mostrando el valor
                // optimista y el usuario creía que estaba aplicado. El error se
                // lee de NiriConfig.lastError, que se recoge en vez de tirarse a
                // /dev/null.
                Rectangle {
                  id: errBar
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  anchors.leftMargin: Theme.pageMargin
                  anchors.rightMargin: Theme.pageMargin
                  anchors.bottomMargin: 20
                  height: errText.implicitHeight + 24
                  radius: Theme.radiusL
                  visible: NiriConfig.lastError !== ""
                  color: Qt.alpha(Theme.danger, 0.14)
                  border.color: Qt.alpha(Theme.danger, 0.4)
                  border.width: Theme.hairline

                  // Se va solo a los pocos segundos: es un aviso, no un panel de
                  // estado, y taparía las filas si se quedara.
                  Timer {
                    id: errTimer
                    interval: 6000
                    onTriggered: NiriConfig.lastError = ""
                  }
                  Connections {
                    target: NiriConfig
                    function onWriteFailed() { errTimer.restart() }
                  }

                  Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Icon {
                      width: 18
                      height: 18
                      anchors.verticalCenter: parent.verticalCenter
                      kind: "warning"
                      size: 18
                      color: Theme.danger
                    }

                    Text {
                      id: errText
                      width: parent.width - 18 - 10 - 16
                      text: NiriConfig.lastError !== ""
                        ? Lang.trf("err.write", { e: NiriConfig.lastError })
                        : ""
                      color: Theme.danger
                      font.pixelSize: Theme.tBodyM
                      wrapMode: Text.WordWrap
                    }
                  }
                }

                // ── Estados sin contenido ───────────────────────────────────
                // Antes esto salía EN BLANCO: ni filas ni título ni una pista,
                // lo que es indistinguible de un panel colgado. Ahora se
                // distingue «no hay nada que buscar» de «esta sección no
                // existe».
                // El estado vacío tiene TRES casos, no dos. Con el filtro de
                // «cambiados» puesto y nada tocado, la sección sí tiene ajustes
                // pero no se ve ninguno, y decir «Sección vacía» era mentir: la
                // que estaba vacía era la lista, no la sección.
                //
                // Y NO se pinta en el editor de atajos: ese apartado no tiene
                // ajustes con valor, y con los binds delante, un «Sección vacía»
                // encima de la lista sería desmentir lo que se está viendo.
                Column {
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.verticalCenter: parent.verticalCenter
                  width: Math.min(parent.width - Theme.pageMargin * 2, 420)
                  spacing: 10
                  visible: !root.bindsSection
                    && ConfigPanel.visibleDefs(root.currentSection).length === 0

                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: ConfigPanel.searching ? Lang.tr("empty.searchTitle")
                       : ConfigPanel.onlyModified ? Lang.tr("empty.modTitle")
                       : Lang.tr("empty.sectionTitle")
                    color: Theme.foreground
                    font.pixelSize: Theme.tTitleM
                    font.weight: Font.DemiBold
                  }

                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: {
                      if (ConfigPanel.searching)
                        return Lang.tr("empty.searchHint")
                      if (ConfigPanel.onlyModified)
                        return ConfigPanel.modifiedTotal() === 0
                          ? Lang.tr("empty.modHint0")
                          : Lang.tr("empty.modHint1")
                      return Lang.tr("empty.sectionHint")
                    }
                    color: Qt.alpha(Theme.muted, 0.9)
                    font.pixelSize: Theme.tBodyM
                  }

                  // Un «no hay nada» sin forma de salir de ahí es un callejón, así
                  // que el botón quita lo que haya puesto. Los dos pueden estar
                  // activos a la vez —buscar «borde» entre lo que has cambiado— y
                  // en ese caso hacen falta los dos.
                  Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    visible: root.pageFiltered

                    TextButton {
                      text: Lang.tr("empty.clearSearch")
                      variant: "tonal"
                      visible: ConfigPanel.searching
                      onClicked: {
                        searchInput.text = ""
                        ConfigPanel.query = ""
                      }
                    }

                    TextButton {
                      text: Lang.tr("empty.clearFilter")
                      variant: "tonal"
                      visible: ConfigPanel.onlyModified
                      onClicked: {
                        ConfigPanel.onlyModified = false
                        root.ensureValid()
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    // ══════════════════════════════════════════════════════════════════════
    // La hoja de gestión de redes y bluetooth
    // ── La sección de Conectividad, al entrar ──────────────────────────────
    //
    // Las filas de redes y de bluetooth enseñan un estado, y ese estado tiene que
    // venir de la shell: sin esto salían diciendo «la radio está apagada» y «esta
    // máquina no tiene adaptador» antes de haber preguntado nada, que es como se
    // gasta la credibilidad de una fila en dos líneas.
    //
    // Cada sección carga solo lo que muestra. Wi‑Fi y cableada piden además
    // los perfiles guardados para que su editor IP viva junto a cada conexión.
    Connections {
      target: root
      function onCurrentSectionChanged(): void {
        if (root.currentSection === "shell-wifi") {
          Devices.pedir("wifi")
          Devices.pedirConexiones()
        } else if (root.currentSection === "shell-bluetooth") {
          Devices.pedir("bt")
        } else if (root.currentSection === "shell-wired"
                   || root.currentSection === "shell-vpn") {
          Devices.pedirConexiones()
        }
      }
    }


  }

  // Escape cierra. Va antes que el Shortcut del buscador a propósito: el del
  // buscador está en el TextInput y se lleva el suyo cuando tiene el foco, así
  // que Escape primero limpia la búsqueda y solo después cierra el panel.
  Shortcut {
    sequence: "Escape"
    context: Qt.WindowShortcut
    enabled: root.open
    onActivated: {
      if (ConfigPanel.searching) { searchInput.text = ""; ConfigPanel.query = "" }
      else root.open = false
    }
  }

  // ---------------------------------------------------------------------------
  // IPC. `openPanel`/`closePanel` y no `show`/`hide`: Quickshell reserva `show`
  // como función integrada del IpcHandler (opera sobre la ventana asociada al
  // handler) y como este cuelga de ShellRoot, no de la FloatingWindow, la
  // llamada no ejecutaba nada y devolvía el listado de funciones del target.
  // El script (scripts/settings-panel.sh) traduce show/hide por compatibilidad.
  // ---------------------------------------------------------------------------
  IpcHandler {
    target: "panel"

    // Sondeo de vida para el script de arranque. No altera nada al preguntar.
    function ping(): string { return "ok" }

    function toggle(): string {
      root.open = !root.open
      return "ok"
    }
    function openPanel(): string {
      root.open = true
      return "ok"
    }
    function closePanel(): string {
      root.open = false
      return "ok"
    }
    // Releer los dos archivos y dar por buena la foto de valores. Ya no hay un
    // botón que lo haga, porque el panel solo lo necesita: resincroniza solo, y
    // una edición hecha a mano ya vuelve a tomar la foto por su cuenta. Se
    // quedan como verbo IPC para cuando venga de un script: abrir el panel
    // recién arrancado, retocar un valor a mano y querer que el panel tome ese
    // estado como punto de partida sin cerrar nada.
    function reload(): string {
      ConfigPanel.reloadAll()
      ConfigPanel._snapped = false
      ConfigPanel.snapshotIfEmpty()
      return "ok"
    }
    function setValue(id: string, value: string): void {
      ConfigPanel.setValue(id, value)
    }

    // Lanzar una acción del panel por su nombre:
    //   qs -c settings-panel ipc call panel action colores-del-fondo
    // Es el MISMO camino que el botón de la fila —ConfigPanel.runAction—, sin
    // tocar la ventana: sirve para lanzar la paleta desde un atajo o un script, y
    // es el verbo que permite comprobar el botón sin ratón.
    function action(id: string): string {
      // Las de la tabla, y también las VIVAS («wifi:…», «bt:…», «cable:…»,
      // «vpn:…», «net:…», «forget:…», «nf:…»): el id de una fila lleva el nombre, así
      // que no cabe en la tabla fija. Sin esta segunda rama, el verbo que
      // existe para comprobar los botones sin ratón se negaba justo con los
      // botones que más lo necesitan —una red, una conexión—, que solo se
      // pueden pulsar con el ratón en una lista que cambia sola.
      var vivo = id.indexOf(":") > 0
        && ["wifi", "bt", "cable", "vpn", "net", "forget", "nf"]
             .indexOf(id.slice(0, id.indexOf(":"))) >= 0
      if (!(id in ConfigPanel.actions) && !vivo) return "no existe la acción " + id
      ConfigPanel.runAction(id)
      return ConfigPanel.actionAviso
    }

    // Escribir un valor de un ajuste ACOPLADO por el camino del enlace: si el
    // grupo está enlazado, el compañero se mueve con él. Es el verbo que
    // permite probar el enlace sin ratón, que en este entorno es la única
    // forma de probarlo.
    function setCoupled(id: string, value: string): void {
      ConfigPanel.setCoupled(id, Number(value))
      return String(ConfigPanel.valueOf(id))
    }

    // Encender o apagar el enlace de un grupo. Devuelve si ha quedado en ON, para
    // poder comprobarlo desde fuera.
    function link(groupId: string): string {
      ConfigPanel.toggleLink(groupId)
      return ConfigPanel.isLinked(groupId) ? "on" : "off"
    }

    // Qué grupos hay en la sección que se está viendo, con cuántos miembros
    // vivos ha dejado cada filtro y si el grupo lleva deslizador. Para
    // comprobar el reparto tarjetas/filas sin ratón.
    function layout(): string {
      var gs = ConfigPanel.clustersOf(root.currentSection)
      var out = []
      for (var i = 0; i < gs.length; i++)
        out.push(gs[i].id + "(" + gs[i].members.length
          + (gs[i].slider ? ",slider" : "") + (gs[i].link ? ",link" : "") + ")")
      return out.join(" ") + " | sueltos=" + ConfigPanel.looseOf(root.currentSection).length
    }

    // Abrir el selector de archivos de un ajuste, por id. Sirve para probar el
    // botón de carpeta sin ratón, y desde un atajo.
    function pick(id: string): string {
      var d = ConfigPanel.defById(id)
      if (!d) return "no existe: " + id
      if (d.picker === undefined) return id + " no lleva selector"
      var v = String(ConfigPanel.valueOf(id) || "")
      if (d.picker === "dir") Picker.pickDir(id, d.label, v)
      else Picker.pickFile(id, d.label, v)
      return "lanzado"
    }

    // Si hay un selector abierto, para poder comprobarlo y para que un atajo
    // pueda cerrarlo.
    function pickBusy(): string {
      return Picker.busy ? "abierto" : "cerrado"
    }

    // Saltar a una seccion (y a su apartado), por id. Sirve desde un script
    // («abremelos bordes directamente») y es la unica forma de comprobar la
    // vista previa sin raton en este entorno.
    function section(id: string): string {
      var sec = ConfigPanel.sectionById(id)
      if (!sec) return "no existe: " + id
      // El apartado se pregunta a ConfigPanel y no se lee de la sección: con
      // los apartados cortados por tarea, el apartado ya no es el mundo del
      // ajuste, así que `world` ("niri" o "shell") no sirve para abrir el nav
      // correcto.
      ConfigPanel.openGroup = ConfigPanel.groupOfSection(id)
      root.currentSection = id
      return "ok · " + ConfigPanel.openGroup
    }

    // Solo los cambiados, por IPC. Devuelve cuantas filas quedan a la vista.
    function onlyModified(on: string): string {
      ConfigPanel.onlyModified = (on === "true" || on === "1" || on === "on")
      root.ensureValid()
      return String(ConfigPanel.visibleDefs(root.currentSection).length)
    }

    // Lo que el PANEL tiene en pantalla ahora mismo, no lo que hay en el
    // archivo. Es la diferencia clave para depurar: si el archivo tiene el
    // valor nuevo y este devuelve el viejo, el panel no se esta enterando; si
    // los dos son el viejo, no se escribio.
    function get(id: string): string {
      return String(ConfigPanel.valueOf(id))
    }

    // Devolver ajustes a su valor. Existen como verbos IPC y no solo como
    // botón por dos razones: se pueden probar sin ratón (no hay forma de
    // inyectar clics en este entorno) y sirven desde un script.
    function restore(section: string): string {
      if (section !== "") {
        ConfigPanel.restoreSection(section)
        return "ok"
      }
      for (var g = 0; g < ConfigPanel.groups.length; g++) {
        var secs = ConfigPanel.visibleSections(ConfigPanel.groups[g].id)
        for (var i = 0; i < secs.length; i++) ConfigPanel.restoreSection(secs[i].id)
      }
      return "ok"
    }

    // Estado de la foto de valores, para depurar: cuántas filas hay, cuántas
    // se han tocado y cuál es la sección de partida.
    function state(): string {
      return "ready=" + ConfigPanel.ready + " snapped=" + ConfigPanel._snapped
        + " group=" + ConfigPanel.openGroup
        + " section=" + root.currentSection
        + " baseline=" + Object.keys(ConfigPanel.baseline).length
        + " modificados=" + ConfigPanel.modifiedTotal()
        + " writing=" + NiriConfig._writing
        + " pending=" + JSON.stringify(NiriConfig._pending)
        + " lastCmd=" + NiriConfig.lastCmd
        + " niriErr=" + JSON.stringify(NiriConfig.lastError)
        + " niri=" + NiriConfig.loaded + " shell=" + ShellConfig.loaded
        // La última acción: qué botón se apretó y qué contestó. Sin esto, el
        // botón de los colores del fondo es lo único del panel que no se puede
        // comprobar desde fuera.
        + " accion=" + ConfigPanel.actionFila
        + " paleta=" + ConfigPanel.actionAviso
        + " paletaCorriendo=" + ConfigPanel.actionCorriendo
        // El alto que le ha dado niri. Como ventana emplazada, el compositor
        // decide el tamaño y no lo cambia mientras usas el panel, así que esto
        // sirve para comprobar que efectivamente no se redimensiona.
        + " h=" + Math.round(win.height) + " w=" + Math.round(win.width)
    }

    // Buscar, por IPC. Devuelve las secciones que casan, para comprobar el
    // filtro sin ratón.
    function search(q: string): string {
      ConfigPanel.query = q
      var out = []
      for (var g = 0; g < ConfigPanel.groups.length; g++) {
        var grp = ConfigPanel.groups[g]
        var secs = ConfigPanel.visibleSections(grp.id)
        for (var i = 0; i < secs.length; i++) {
          var s = secs[i]
          out.push(s.title + "(" + ConfigPanel.searchCount(s.id) + ")")
        }
      }
      return out.length === 0 ? "sin resultados" : out.join(", ")
    }
  }
}
