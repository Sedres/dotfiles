import QtQuick
import QtQuick.Controls
import qs.services
import qs.components
import qs.components.controls

// Una fila: la etiqueta a la izquierda, el control a la derecha.
//
// ══════════════════════════════════════════════════════════════════════════
// EL TIPO DE CONTROL LO DECIDE LA DEFINICIÓN DEL AJUSTE
// ══════════════════════════════════════════════════════════════════════════
//
//   bool            interruptor
//   int / float     deslizador + número, SI su grupo lleva deslizador
//                   (ConfigPanel.clusters), y solo el número si no lo lleva
//   enum ≤ 3        botón segmentado: las opciones, todas a la vez
//   enum ≥ 4        desplegable
//   enum            desplegable SIEMPRE si el ajuste lo pide con
//                   `control: "dropdown"` (el idioma, cuya lista crece)
//   color           muestra del color + hexadecimal
//   string          campo de texto, y botón de carpeta si guarda una RUTA
//   action          un botón, y el aviso de lo que hizo o de por qué no pudo
//   sheet           un botón que abre una hoja de gestión (redes, bluetooth)
//
//   Los tres del formulario IPv4 del panel grande —no guardan un ajuste, sino
//   que le escriben al formulario que vive en `Devices` y se pintan debajo del
//   perfil correspondiente en Wi‑Fi o Cableada:
//   netmethod       segmentado DHCP / IP estática
//   nettext         campo de texto atado a un campo del borrador
//   netapply        el botón «Aplicar»
//
// La regla del deslizador está en `ConfigPanel.hasSlider` y no aquí: es una
// decisión sobre qué ajustes la merecen, y si viviera en cada fila habría
// setenta y cinco sitios donde tocarla.
//
// ══════════════════════════════════════════════════════════════════════════
// TRES COSAS QUE NO SON ESTÉTICA
// ══════════════════════════════════════════════════════════════════════════
//
// 1. La etiqueta ENVUELVE en vez de cortarse con puntos suspensivos. Sin el
//    raíl el ancho lo hay de sobra, así que el nombre entero siempre se lee:
//    "Sombra: desplazamiento vertical" no sale como "Sombra: desplazam…", que
//    no dice nada. El alto lo manda el texto y el control se recentra.
//
// 2. El botón ↺ solo aparece si el valor difiere de la foto que se tomó al
//    abrir el panel. Sin él, tocar un ajuste y arrepentirse obligaba a
//    acordarse del valor y escribirlo a mano.
//
// 3. El hueco del ↺ se reserva SIEMPRE, se pinte o no. Si el hueco apareciese
//    con el botón, la etiqueta saltaría al tocar un ajuste, y un texto que
//    salta al cambiar nada es peor que 40 px de hueco de siempre.
Item {
  id: root

  // `modelData` es required a propósito, y no un `defId` normal. El Repeater
  // solo inyecta `modelData` a un delegate que declare alguna required property
  // si la declara explícitamente: con `required property string defId` y
  // `defId: modelData` en el delegate, `modelData` llegaba indefinido y la fila
  // se quedaba sin ajuste. Declarándolo aquí, el Repeater lo pasa solo.
  required property var modelData
  readonly property string defId: String(root.modelData)

  // La definición se SIGUE, no se copia. Antes se asignaba una vez en
  // `onDefIdChanged`/`Component.onCompleted`, y las filas de red se quedaban con
  // la definición del momento en que se crearon: al abrir el formulario IPv4,
  // `ConfigPanel` rehace su tabla de filas vivas (`_devices`) pero el delegado
  // seguía mirando el objeto viejo, así que ni el botón pasaba a «Cerrar» ni la
  // fila sabía que tenía que desplegarse. Como binding, el cambio de `_devices`
  // avisa y la definición se vuelve a pedir.
  //
  // Los ajustes normales no pagan nada: `defById` los encuentra en su tabla
  // (objetos estables) y ni siquiera llega a leer `_devices`.
  readonly property var def: ConfigPanel.defById(root.defId)

  // Dentro de una tarjeta de grupo la fila no pinta su propia superficie: la
  // del grupo. Afuera, sí, y con el hover como realce.
  property bool grouped: false
  readonly property bool numeric: root.def && (root.def.type === "int" || root.def.type === "float")
  readonly property bool compact: root.def && ["shell-wifi", "shell-bluetooth",
    "shell-wired", "shell-vpn"].indexOf(root.def.section) >= 0
  // En una tarjeta con deslizador, la etiqueta y su explicación van ARRIBA y el
  // control ocupa la línea de abajo. En una fila suelta —switch, campo, enum o
  // número sin pareja— se conserva la disposición horizontal. Esto evita que
  // etiqueta y pista queden separadas por un bloque vacío de 150–200 px en las
  // tarjetas anchas.
  readonly property bool stacked: root.grouped && root.numeric && ConfigPanel.hasSlider(root.defId)
  readonly property int sideInset: root.grouped ? Theme.cardPadX : 20

  // Ancho de la columna de control. Se estrecha primero para reservar un mínimo
  // legible al texto; los márgenes del cálculo son los mismos que los de la
  // etiqueta y la columna de control de abajo.
  readonly property int controlW: {
    var natural = Theme.controlWidth
    var inset = root.grouped ? Theme.cardPadX : 20
    var avail = root.width - inset * 2 - Theme.restoreW - Theme.labelMinWidth
    if (avail >= natural) return natural
    return Math.max(Theme.controlWidthNarrow, avail)
  }

  // El alto lo fija el deslizador expresivo: 44 de manija + 16 de aire a cada
  // lado = 76. Si la etiqueta envuelve a tres líneas, la fila crece por encima
  // de eso; en una fila apilada también se suma el bloque de etiqueta, su aire y
  // los márgenes superior/inferior.
  readonly property int minHeight: root.compact ? 58 : Theme.rowMinHeight

  // La cabecera de la fila: la línea de etiqueta + control, con SU alto. Antes
  // el formulario IPv4 vivía dentro de la fila y esta crecía hacia abajo; ahora
  // los campos son filas hermanas que van detrás (ver `sub`), así que la fila
  // solo tiene esta línea. La zona `header` se conserva porque el ancla de la
  // etiqueta y del control es ella y no la fila: con las dos iguales es lo
  // mismo, y deja el sitio preparado si algo vuelve a crecer.
  readonly property int headerH: root.stacked
    ? labelBlock.implicitHeight + Theme.stackGap + Theme.sliderH + Theme.stackPadY * 2
    : Math.max(root.minHeight, labelBlock.implicitHeight + (root.compact ? 20 : 32))
  height: root.headerH

  // Una fila «sub» es un campo del formulario IPv4 del perfil que tiene justo
  // encima: no es un ajuste suelto, va pegada a él. Lo único que cambia es el
  // filete de encima (`subTop`), que separa la cabecera del perfil de sus
  // campos sin dibujar una tarjeta dentro de la tarjeta.
  readonly property bool sub: root.def !== null && root.def.sub === true
  readonly property bool subTop: root.sub && root.def.subTop === true

  // ══════════════════════════════════════════════════════════════════════════
  // EL ALTO DE LA ETIQUETA NO SE MIDE A MANO
  // ══════════════════════════════════════════════════════════════════════════
  //
  // Antes lo hacía una función que sumaba a mano «lo que mide la etiqueta + lo
  // que mide la descripción», y se llamaba desde el `onHeightChanged` de cada
  // texto. Con dos textos funcionaba; al añadir el tercero —el aviso de una
  // acción— la fila NO crecía al aparecer el aviso y el texto se salía de su
  // tarjeta encima de la siguiente. El motivo es que un texto invisible no da
  // señal de `onHeightChanged` al hacerse visible, así que la suma se quedaba
  // con la cuenta de antes. Arreglarlo era tocar tres señales, y el cuarto texto
  // que se añadiera volvería a caer en lo mismo.
  //
  // Ahora el bloque de etiqueta es un `Column` con `spacing: Theme.labelGap`:
  // el alto es el suyo, sin sumas, y un `Column` ni suma ni coloca los hijos que
  // no están visibles. No hay nada que re-medir ni que se pueda quedar corto.

  property real numValue: 0

  // Si este ajuste lleva selector de archivos. Solo lo declaran los que de
  // verdad son una RUTA: un campo que guarda `systemctl poweroff` no puede
  // llevar selector, porque daría `/usr/bin/systemctl` y tiraría el argumento.
  readonly property bool hasPicker: root.def !== null
                                   && root.def.picker !== undefined
                                   && (root.def.picker === "dir" || root.def.picker === "file")

  // Lo que devuelva el selector se escribe como si lo hubiera tecleado el
  // usuario, que es el mismo camino que el `TField`.
  Connections {
    target: Picker
    function onPicked(id, path) {
      if (id === root.defId) ConfigPanel.setValue(root.defId, path)
    }
  }

  function _sync(): void {
    if (!root.def) return
    // ── El formulario IPv4, antes de la guarda del valor ──────────────────
    //
    // Estos no son ajustes: no hay nada guardado que `valueOf` pueda devolver
    // (devuelve null y el `if` de abajo los descartaría), sino campos del
    // borrador que vive en `Devices`. Se copian del borrador y fuera; si no,
    // al cambiarse de perfil el campo se quedaría con la IP de antes.
    if (root.def.type === "netmethod") {
      netSegCtl.value = Devices.borrador.manual ? "manual" : "auto"
      return
    }
    if (root.def.type === "nettext") {
      netFieldCtl.text = String(Devices.borrador[root.def.campo] || "")
      return
    }
    var v = ConfigPanel.valueOf(root.defId)
    if (v === null || v === undefined) return
    switch (root.def.type) {
    case "bool":
      switchCtl.checked = (v === true)
      break
    case "int":
    case "float":
      root.numValue = Number(v)
      break
    case "enum":
      ddCtl.value = String(v)
      segCtl.value = String(v)
      break
    case "color":
      colorCtl.value = String(v)
      break
    case "string":
      fieldCtl.text = String(v)
      break
    }
  }

  // Al cambiar de fila (o de definición, en las filas vivas) se recopian los
  // valores. `callLater` porque en mitad del cambio de `defId` los controles
  // todavía no existen.
  onDefChanged: Qt.callLater(root._sync)
  Component.onCompleted: root._sync()

  // Refresco cuando cambia el mundo de debajo: niri recarga solo, la shell
  // confirma por IPC. Un solo par de Connections en vez de uno por fila.
  Connections {
    target: ConfigPanel
    function onBaselineChanged(): void { root._sync() }
  }
  Connections {
    target: NiriConfig
    function onValuesReloaded(): void { root._sync() }
  }
  Connections {
    target: ShellConfig
    function onValuesReloaded(): void { root._sync() }
  }
  // El formulario IPv4 se mueve por SU camino: no hay un valor guardado que
  // refrescar, sino el borrador de `Devices` (cada tecla, y la relectura que
  // hace la shell al cambiar de perfil o tras aplicar). Sin esto, al abrir otra
  // conexión los campos se quedarían con los del perfil anterior.
  Connections {
    target: Devices
    function onBorradorChanged(): void { root._sync() }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // La superficie
  // ══════════════════════════════════════════════════════════════════════════
  // En una tarjeta de grupo, la superficie es la del grupo y la fila solo pone
  // un realce al pasar el ratón. Fuera, la fila es una ficha propia.
  Rectangle {
    anchors.fill: parent
    radius: root.grouped ? Theme.radiusM : Theme.radiusL
    color: {
      if (root.grouped) return rowArea.containsMouse ? Theme.surface(Theme.sHigh)
                                                     : "transparent"
      return Theme.card(rowArea.containsMouse)
    }
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
  }

  // Marca de «esto se ha tocado». Una barra de acento de 3 px pegada al
  // borde izquierdo, como el filete de selección de la barra lateral: la misma
  // forma para el mismo significado en las dos columnas del panel.
  //
  // Y NO es un borde alrededor de la fila. Un borde dibujaría un rectángulo
  // entero alrededor de un control, que en una tarjeta de grupo se leería como
  // una ficha dentro de la ficha, y además pulsaría los 68 px de alto.
  Rectangle {
    id: mark
    width: 3
    height: header.height - 28
    radius: Theme.pill(width)
    anchors.left: parent.left
    anchors.leftMargin: root.grouped ? Theme.cardPadX - 10 : 8
    anchors.verticalCenter: header.verticalCenter
    color: Theme.accent
    opacity: root.modified ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.motionMed } }
  }

  readonly property bool modified: ConfigPanel.isModified(root.defId)

  // ══════════════════════════════════════════════════════════════════════════
  // La cabecera
  // ══════════════════════════════════════════════════════════════════════════
  // La línea de siempre (etiqueta + control), con su alto fijo (`headerH`).
  // No pinta nada: existe porque la etiqueta y el control se centran en ELLA
  // y no en la fila entera. En una fila normal da igual; en una fila
  // desplegable, que crece hacia abajo con los campos del formulario, centrar
  // en la fila entera descendería la etiqueta y la metería en los campos.
  Item {
    id: header
    width: parent.width
    height: root.headerH
  }

  // ══════════════════════════════════════════════════════════════════════════
  // La etiqueta
  // ══════════════════════════════════════════════════════════════════════════
  Column {
    id: labelBlock
    anchors.left: header.left
    anchors.leftMargin: root.sideInset
    // `Theme.restoreW` y no un número escrito aquí: este margen y el cálculo de
    // `controlW` comparten el hueco del ↺, así que no pueden descuadrarse.
    anchors.right: root.stacked ? header.right : control.left
    anchors.rightMargin: root.stacked ? root.sideInset : Theme.restoreW
    anchors.top: root.stacked ? header.top : undefined
    anchors.topMargin: root.stacked ? Theme.stackPadY : 0
    anchors.verticalCenter: root.stacked ? undefined : header.verticalCenter
    spacing: Theme.labelGap
    // `implicitHeight` no pone el tamaño real del `Item` en QML. Sin esta
    // asignación, el bloque mide 0 y `verticalCenter` centra el borde superior
    // del texto, mientras el control se centra por sus 44 px reales.
    height: implicitHeight

    Text {
      id: label
      width: parent.width
      text: root.def ? root.def.label : ""
      color: Theme.foreground
      font.pixelSize: Theme.tBodyL
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      elide: Text.ElideRight
      // 1.3 y no 1.2: con 1.2, un 16 px mide 19,2 de alto y las tres líneas de
      // un nombre largo se leen como un bloque macizo. 1.3 son 20,8, que es lo
      // que tarda la `bodyLarge` de Material (16/24) en una línea de verdad.
      lineHeight: 1.3
    }

    // Para qué sirve el ajuste. Se muestra SIEMPRE que exista. Al principio se
    // ocultaba en las etiquetas cortas y, como casi todas lo son, no se veía
    // nunca: quedaba media fila de aire bajo cada etiqueta que no era de nada.
    Text {
      id: desc
      visible: root.def && root.def.desc !== undefined && root.def.desc !== ""
      width: parent.width
      text: root.def ? (root.def.desc || "") : ""
      color: Qt.alpha(Theme.muted, 0.9)
      font.pixelSize: Theme.tBodyM
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      elide: Text.ElideRight
      lineHeight: 1.3
    }

    // El resultado de una acción: qué colores salieron, o por qué no.
    //
    // VA DENTRO del bloque de etiqueta, y no como hermana de la fila. Como
    // hermana, su `y` se medía en coordenadas de la fila mientras `desc.y` se
    // medía en las del bloque, que está centrado: las dos medidas no se comparan
    // y el texto salía por la izquierda de la tarjeta, encima de la descripción.
    //
    // Y hace falta: sin esta línea, el botón «Coger los colores del fondo» sería una
    // caja que funciona o no. El fallo es justo el caso que más lo necesita —si
    // matugen no está, la imagen no se abre o el esquema no se entiende—, porque
    // sin esto el clic no daría ninguna señal y, con las tres fichas sin cambiar,
    // parecería que el botón está roto.
    // El estado en vivo de una fila de hoja: cuántas redes hay, a cuál se está
    // conectado, cuántos dispositivos. Se calcula AQUÍ y no se guarda en
    // ConfigPanel porque es una función pura de la fila y de su servicio: si
    // viviera en el modelo haría falta un sitio donde publicarlo y otro desde el
    // que invalidarlo, y dos sitios que se olvidan de invalidar enseñan un
    // número viejo sin avisar de nada.
    Text {
      id: estadoHoja
      visible: root.def && root._estadoVivo() !== ""
      width: parent.width
      text: root._estadoVivo()
      color: Qt.alpha(Theme.muted, 0.9)
      font.pixelSize: Theme.tBodyM
      wrapMode: Text.WordWrap
      maximumLineCount: 2
      elide: Text.ElideRight
      lineHeight: 1.3
    }

    Text {
      id: aviso
      visible: root.def && ConfigPanel.actionFila === root.defId
                           && ConfigPanel.actionAviso !== ""
      width: parent.width
      text: ConfigPanel.actionAviso
      color: ConfigPanel.actionFallo ? Theme.danger : Theme.accent
      font.pixelSize: Theme.tBodyM
      wrapMode: Text.WordWrap
      maximumLineCount: 3
      elide: Text.ElideRight
      lineHeight: 1.3
    }
  }

  // Capa de hover de la FILA ENTERA, declarada antes de la columna de control.
  // El último hermano se pinta encima en QML; si este `MouseArea` se declara
  // después del control, tapa la pista del deslizador y se come sus clics.
  //
  // En las filas desplegables es además el gatillo: pulsar la cabecera abre o
  // cierra el formulario, como en un desplegable normal. Se ancla a `header` y
  // no a la fila entera a propósito: así el clic cae en el AIRE de entre campo
  // y campo —o en el de encima del primero— y no cierra el formulario a mitad
  // de teclear una IP. Los campos, además, van declarados después y se comen
  // sus propios clics.
  MouseArea {
    id: rowArea
    anchors.fill: header
    hoverEnabled: true
    cursorShape: root.def && root.def.expandable === true
      ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: {
      // `expandAction` y no `action`: en la fila cableada la acción principal
      // es conectar/desconectar, y el desplegado va por la de al lado.
      if (root.def && root.def.expandable === true)
        ConfigPanel.runAction(root.def.expandAction)
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // La columna de control
  // ══════════════════════════════════════════════════════════════════════════
  // Ancho FIJO para que los controles de filas distintas caigan en la misma
  // columna; la etiqueta se lleva lo que sobre y envuelve.
  Item {
    id: control
    x: root.stacked ? root.sideInset : parent.width - root.sideInset - width
    width: root.stacked ? parent.width - root.sideInset * 2 : root.controlW
    height: Math.min(header.height, Theme.sliderH)
    y: root.stacked
      ? labelBlock.y + labelBlock.height + Theme.stackGap
      : (header.height - height) / 2
    // ── int / float con deslizador: los ACOPLADOS ───────────────────────
    // Va DENTRO de `control`, y no como hermano suyo con `anchors.fill:
    // parent`: siendo hermano, `parent` es la FILA entera, y la pista se
    // estiraba de borde a borde por debajo de la etiqueta. Anidado, `parent` es
    // la columna de 360 y `fill` es lo que se quiere.
    //
    // El número va a la derecha de la pista y la unidad DENTRO del campo, así
    // que la pista se ancla al campo: si no, al cambiar la unidad la pista se
    // alargaba o se metía debajo del número según el ajuste.
    Item {
      id: sliderWrap
      anchors.fill: parent
      // El botón de volver se coloca dentro de la línea del slider en las filas
      // apiladas, así que se reserva su hueco siempre y la pista no salta al
      // aparecer una modificación.
      // En modo apilado el ↺ ocupa 40 px y se deja un hueco de 8 antes de la
      // pista. El propio `TSlider` añade 4 px de margen interior.
      anchors.leftMargin: root.stacked ? Theme.restoreW - 8 : 0
      visible: root.def && (root.def.type === "int" || root.def.type === "float")
                          && ConfigPanel.hasSlider(root.defId)

      TNumber {
        id: numCtl
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        value: root.numValue
        from: root.def ? (root.def.min !== undefined ? root.def.min : 0) : 0
        to: root.def ? (root.def.max !== undefined ? root.def.max : 1) : 1
        step: root.def ? (root.def.step !== undefined ? root.def.step : 1) : 1
        decimals: root.def && root.def.type === "float"
          ? (root.def.step < 1 ? 2 : 0)
          : 0
        unit: root.def && root.def.subtitle !== undefined ? (root.def.subtitle || "") : ""
        // `setCoupled` y no `setValue`: si el grupo está enlazado, mover este
        // ajuste arrastra al compañero. La regla vive en ConfigPanel para que
        // ninguna fila tenga que saber qué ajustes van emparejados.
        onCommitted: (v) => ConfigPanel.setCoupled(root.defId, v)
      }

      TSlider {
        id: sliderCtl
        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.right: numCtl.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        from: root.def ? (root.def.min !== undefined ? root.def.min : 0) : 0
        to: root.def ? (root.def.max !== undefined ? root.def.max : 1) : 1
        step: root.def ? (root.def.step !== undefined ? root.def.step : 1) : 1
        value: root.numValue
        // `live` mueve el número de al lado CON la manija. Sin esto el valor
        // solo se escribiría al soltar, y el campo iría un paso por detrás de lo
        // que se está viendo.
        onLive: (v) => { root.numValue = v }
        onCommitted: (v) => ConfigPanel.setCoupled(root.defId, v)
      }
    }
  }

  // ── bool ─────────────────────────────────────────────────────────────────
  TSwitch {
    id: switchCtl
    anchors.right: control.right
    anchors.verticalCenter: control.verticalCenter
    visible: root.def && root.def.type === "bool"
    onToggled: (checked) => ConfigPanel.setValue(root.defId, checked)
  }

  // ── int / float SUELTOS: solo el número, sin pista ──────────────────────
  // Son los valores discretos o puntuales que no ganan nada con arrastrar; se
  // clavan antes escribiendo el número. Las proporciones y las medidas de
  // paneles que sí conviene comparar van en su tarjeta con deslizador.
  TNumber {
    id: loneNum
    anchors.right: control.right
    anchors.verticalCenter: control.verticalCenter
    visible: root.def && (root.def.type === "int" || root.def.type === "float")
                        && !ConfigPanel.hasSlider(root.defId)
    value: root.numValue
    from: root.def ? (root.def.min !== undefined ? root.def.min : 0) : 0
    to: root.def ? (root.def.max !== undefined ? root.def.max : 1) : 1
    step: root.def ? (root.def.step !== undefined ? root.def.step : 1) : 1
    decimals: root.def && root.def.type === "float" ? (root.def.step < 1 ? 2 : 0) : 0
    unit: root.def && root.def.subtitle !== undefined ? (root.def.subtitle || "") : ""
    onCommitted: (v) => ConfigPanel.setValue(root.defId, v)
  }

  // ── enum de dos o tres: segmentado ──────────────────────────────────────
  // El botón segmentado. Ocupa TODA la columna, no 240: el presupuesto de
  // caracteres de `ConfigPanel.usesSegment` está calculado sobre el ancho
  // entero, y si el segmentado se quedara corto, el texto saldría cortado
  // justo en los valores que sí caben.
  TSegmented {
    id: segCtl
    anchors.right: control.right
    anchors.verticalCenter: control.verticalCenter
    width: control.width
    visible: ConfigPanel.usesSegment(root.def, control.width)
    options: ConfigPanel.optionsOf(root.def)
    labels: ConfigPanel.labelsOf(root.def)
    onSelected: (v) => ConfigPanel.setValue(root.defId, v)
  }

  // ── enum de cuatro o más: desplegable ───────────────────────────────────
  TDropdown {
    id: ddCtl
    // Las listas de cada máquina no se piden al arrancar el panel, sino justo
    // antes de abrir el desplegable: hasta entonces no hacen falta, y `fc-list`
    // recorre las 247 familias de fuente cada vez.
    Component.onCompleted: ConfigPanel.askCatalog(root.def)
    anchors.right: control.right
    anchors.verticalCenter: control.verticalCenter
    visible: root.def && root.def.type === "enum"
                        && !ConfigPanel.usesSegment(root.def, control.width)
    options: ConfigPanel.optionsOf(root.def)
    labels: ConfigPanel.labelsOf(root.def)
    onSelected: (v) => ConfigPanel.setValue(root.defId, v)
  }

  // ── color ──
  ColorField {
    id: colorCtl
    anchors.right: control.right
    anchors.verticalCenter: control.verticalCenter
    width: Math.min(control.width, 240)
    visible: root.def && root.def.type === "color"
    // Para qué se usa, que es lo que decide el mínimo del veredicto. Por defecto
    // «texto», que es el caso mayoritario; el fondo lo dice explícito porque es el
    // único que no se puede medir contra sí mismo.
    uso: root.def && root.def.uso !== undefined ? root.def.uso : "texto"
    onCommitted: (v) => ConfigPanel.setValue(root.defId, v)
  }

  // El recuento de debajo de la fila del botón: cuántas redes hay y a cuál se
  // está conectado, o cuántos dispositivos emparejados.
  //
  // Sin esto, una lista de quince redes no dice en ninguna parte cuántos son
  // quince. Y solo pinta en las dos filas del botón de buscar: en las de cada
  // red o cada dispositivo sobra, porque cada una ya dice lo suya y repetirlo
  // quince veces es ruido.
  function _estadoVivo(): string {
    if (!root.def) return ""
    // ── Las filas de conexiones, con SU bandera ──
    //
    // No pasan por `Devices.cargado` (el de wifi/bt): quien entra a la sección
    // de cableada sin haber abierto nunca la de redes no tendría wifi cargado y
    // el estado del cable se quedaría vacío para siempre. Su dato es
    // `conListo`, que se llena al pedir las conexiones al entrar.
    if (root.def.action === "wired:estado") {
      if (!Devices.conListo) return ""
      if (!Devices.cableConectado) return Lang.tr("dev.noCable.short")
      var dev = ""
      for (var e = 0; e < Devices.conexiones.length; e++) {
        var ce = Devices.conexiones[e]
        if (ce.tipo === "ethernet" && ce.activo && ce.dispositivo !== "") {
          dev = ce.dispositivo
          break
        }
      }
      return dev !== "" ? Lang.trf("dev.conOn", { d: dev })
                        : Lang.tr("dev.conOnNoDev")
    }
    if (root.def.action === "vpn:estado") {
      if (!Devices.conListo) return ""
      if (Devices.vpnOcupada) return Lang.tr("dev.vpnBusy")
      if (!Devices.tunelActivo) return Lang.tr("dev.tunelOff")
      var per = ""
      for (var v2 = 0; v2 < Devices.conexiones.length; v2++) {
        var cv = Devices.conexiones[v2]
        if (cv.tipo === "vpn" && cv.activo) { per = cv.nombre; break }
      }
      return per !== "" ? Lang.trf("dev.tunelPerfil", { n: per })
                        : Lang.tr("dev.tunelCli")
    }
    if (root.def.action === "nf:estado") {
      if (Devices.formPerfil === "") return ""
      if (Devices.formAplicando) return Lang.tr("net.aplicando")
      if (!Devices.formListo) return Lang.tr("net.leyendo")
      // La dirección EN VIVO de la interfaz, que es la única que dice la verdad
      // en DHCP: el perfil guarda vacío, y el formulario sin esto no diría qué
      // IP tiene la máquina ahora.
      var s = ""
      if (Devices.formVivo !== "") s = Lang.trf("net.vivo", { d: Devices.formVivo })
      else if (Devices.formManual) s = Lang.tr("net.sinIp")
      else s = Lang.tr("net.dhcpAhora")
      if (Devices.formError !== "") s = Devices.formError
      return s
    }
    // Sin respuesta de la shell no se dice nada: se deja la línea vacía en vez de
    // escribir un estado de mentira.
    if (!Devices.cargado) return ""
    if (root.def.action === "buscar-redes") {
      var r = Devices.redes.length
      var enUso = []
      for (var i = 0; i < Devices.redes.length; i++)
        if (Devices.redes[i].enUso) enUso.push(Devices.redes[i].ssid)
      var base = r === 0 ? Lang.tr("dev.noNets.t")
               : r === 1 ? Lang.tr("dev.netsOne")
                         : Lang.trf("dev.netsN", { n: r })
      return enUso.length > 0
        ? base + " · " + Lang.tr("dev.connectedTo") + " " + enUso.join(", ")
        : base
    }
    if (root.def.action === "buscar-dispositivos") {
      if (Devices.btSinAdaptador) return ""
      if (Devices.btApagado) return Lang.tr("dev.btOffNothing")
      var n = Devices.dispositivos.length
      return n === 0 ? Lang.tr("dev.devNone")
                     : (n === 1 ? Lang.tr("dev.devOne")
                                : Lang.trf("dev.devN", { n: n }))
    }
    return ""
  }

  // ── action: un botón, no un valor ───────────────────────────────────────
  // El rótulo va aparte del nombre de la fila: la fila dice QUÉ es («Colores
  // del fondo») y el botón dice qué hace al apretarlo. Con el mismo texto en los
  // dos sitios la fila entera se lee «Colores del fondo: Colores del fondo».
  //
  // Mientras corre: apagado y con otro rótulo. Un botón que se puede apretar
  // mientras matugen está leyendo una imagen de 8k no es un botón con el trabajo
  // hecho, son dos trabajos a la vez.
  TextButton {
    id: actionBtn
    anchors.right: control.right
    anchors.verticalCenter: control.verticalCenter
    // Sin rótulo no hay botón. Lo necesitan las filas que solo informan —«activa
    // el Bluetooth para verlos»—: un botón con el texto vacío sería una píldora
    // vacía que parece un botón y no hace nada.
    visible: root.def && root.def.type === "action"
             && root.def.button !== undefined && root.def.button !== ""
    variant: "tonal"
    // Se queda en su columna pase lo que pase. Sin esto, un rótulo más largo que
    // la columna —que es justo lo que pasa con «Coger los colores del fondo» en
    // ventanas estrechas— salía por la izquierda encima de la etiqueta.
    width: Math.min(implicitWidth, control.width)
    readonly property bool busy: ConfigPanel.actionCorriendo
                                     && ConfigPanel.actionFila === root.defId
    text: busy ? Lang.tr("wp.looking")
               : (root.def && root.def.button !== undefined ? root.def.button : "")
    enabled: !busy
    onClicked: ConfigPanel.runAction(root.def.action)
  }

  // ── button2: la acción secundaria de la MISMA fila ──────────────────────
  //
  // Va a la izquierda del botón principal y es más discreta (variante «text»):
  // el peso de la fila se lo lleva lo que hace, no lo que borra. Lo necesita la
  // fila de una red guardada —«Editar IP» a la derecha, «Olvidar» al lado— y
  // la de un cable —conectar y editar, sin duplicated filas—.
  //
  // Olvidar un perfil borra también la contraseña guardada y eso no se puede
  // deshacer, así que con `confirm2` el botón se arma en dos pasos como en la
  // hoja de la píldora: el primer clic lo pone en rojo y a secas («¿Seguro?»),
  // el segundo —dentro de 4 s— es el que manda el borrado. Si te vas a otra
  // cosa el temporizador lo desarma solo: queda nada pillado.
  Timer {
    id: confirm2Timer
    interval: 4000
    onTriggered: confirm2Armed = false
  }
  property bool confirm2Armed: false
  TextButton {
    id: actionBtn2
    anchors.right: actionBtn.left
    anchors.rightMargin: actionBtn.visible ? 8 : 0
    anchors.verticalCenter: control.verticalCenter
    visible: root.def && root.def.type === "action"
             && root.def.button2 !== undefined && root.def.button2 !== ""
             && root.def.action2 !== undefined && actionBtn.visible
    variant: "text"
    // Cede a la del principal lo que no le sobra: en una columna estrecha dos
    // píldoras juntas no caben, y el que se queda es el secundario.
    width: Math.min(implicitWidth,
                    Math.max(0, control.width - actionBtn.width - 8))
    color: confirm2Armed ? Theme.danger : Theme.accent
    text: confirm2Armed ? Lang.tr("dev.forgetConfirm")
           : (root.def && root.def.button2 !== undefined ? root.def.button2 : "")
    enabled: !actionBtn.busy
    onClicked: {
      if (!(root.def && root.def.confirm2)) {
        ConfigPanel.runAction(root.def.action2)
        return
      }
      if (!root.confirm2Armed) {
        root.confirm2Armed = true
        confirm2Timer.restart()
        return
      }
      confirm2Timer.stop()
      root.confirm2Armed = false
      ConfigPanel.runAction(root.def.action2)
    }
  }

  // ── string ──
  TField {
    id: fieldCtl
    anchors.verticalCenter: header.verticalCenter
    // Con botón de carpeta el campo se para ANTES de él. No se usa un margen
    // negativo, sino el propio botón como ancla: el botón es `visible: false`
    // cuando el ajuste no lleva selector, y así la columna de control no se
    // mueve de golpe al aparecer.
    anchors.right: root.hasPicker ? pickBtn.left : control.right
    anchors.rightMargin: root.hasPicker ? 8 : 0
    width: Math.min(control.width - (root.hasPicker ? 48 : 0), 320)
    visible: root.def && root.def.type === "string"
    onCommitted: (t) => ConfigPanel.setValue(root.defId, t)
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Controles IPv4 (dentro de la sección Wi‑Fi o Cableada del perfil abierto)
  // ══════════════════════════════════════════════════════════════════════════
  // No escriben un ajuste guardado: le ENCIENDEN el borrador de `Devices` (una
  // copia local de lo que la shell tiene en `NetAdmin`) y «Aplicar» se lo manda
  // entero de una vez. El motivo es el mismo que en un formulario web: si cada
  // tecla lanzara un `nmcli modify`, escribir una IP dejaría media docena de
  // perfiles rotos en el camino hasta terminar de teclearla.
  //
  // Los tres se quedan en la COLUMNA de control como el resto, y comparten
  // `enabled`: mientras la shell lee o aplica, no se puede tocar nada, porque
  // lo que se teclearía se perdería con la relectura.

  // ── netmethod: DHCP o IP estática ──
  TSegmented {
    id: netSegCtl
    anchors.right: control.right
    anchors.verticalCenter: control.verticalCenter
    width: control.width
    visible: root.def && root.def.type === "netmethod"
    options: ["auto", "manual"]
    labels: [Lang.tr("net.auto"), Lang.tr("net.manual")]
    // El valor va por sync y no por binding: `TSegmented` se guarda lo que se
    // pulsa de forma imperativa, y una binding que no se vuelve a escribir se
    // rompe al primer clic. Es el mismo camino que el `segCtl` de los enum.
    value: "auto"
    enabled: Devices.formListo && !Devices.formAplicando
    onSelected: (v) => Devices.setBorrador("manual", v === "manual")
  }

  // ── nettext: dirección, puerta de enlace y DNS ──
  TField {
    id: netFieldCtl
    anchors.verticalCenter: header.verticalCenter
    anchors.right: control.right
    width: Math.min(control.width, 320)
    visible: root.def && root.def.type === "nettext"
    mono: true
    // Los campos solo se tocan con el método en manual: con DHCP la dirección
    // la pone el router, y un campo editable que no manda a nada es una trampa.
    // Se pregunta al BORRADOR (lo que se acaba de pulsar), no a `formManual`
    // (lo que hay guardado): al pasar a «Estática» el guardado sigue siendo
    // DHCP hasta que se aplica, así que con aquel los campos se quedaban
    // apagados y no había forma de escribir la IP.
    enabled: Devices.formListo && !Devices.formAplicando && Devices.borrador.manual
    opacity: enabled ? 1 : 0.5
    // Cada tecla actualiza el borrador. Si fuera solo al salir del campo,
    // «Aplicar» —que se clica sin que el campo pierda el foco, porque los
    // botones de aquí no se lo quitan— mandaría a la shell las últimas letras
    // sin teclear. `committed` sigue existiendo para los ajustes normales.
    onEdited: (t) => Devices.setBorrador(root.def.campo, t)
  }

  // ── netapply: el botón de aplicar ──
  TextButton {
    id: netApplyBtn
    anchors.right: control.right
    anchors.verticalCenter: control.verticalCenter
    width: Math.min(implicitWidth, control.width)
    visible: root.def && root.def.type === "netapply"
    variant: "tonal"
    text: Devices.formAplicando ? Lang.tr("net.aplicando")
                                : (root.def && root.def.button ? root.def.button : "")
    enabled: Devices.formListo && !Devices.formAplicando
    onClicked: ConfigPanel.runAction(root.def.action)
  }

  // Botón de carpeta: abre el selector del sistema. Va AL LADO del campo, nunca
  // encima. Estaba anclado con 4 px de margen, o sea dentro del campo: el icono
  // se pintaba encima de la píldora y de su borde redondeado.
  Rectangle {
    id: pickBtn
    anchors.right: control.right
    anchors.verticalCenter: header.verticalCenter
    width: Theme.touchTarget
    height: Theme.touchTarget
    radius: Theme.pill(width)
    visible: root.hasPicker
    color: pickArea.containsMouse ? Theme.surface(Theme.sHigh) : "transparent"
    border.color: Qt.alpha(Theme.foreground, pickArea.containsMouse
      ? Theme.outline : Theme.outlineVariant)
    border.width: Theme.hairline
    opacity: Picker.busy ? 0.4 : 1
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on opacity { NumberAnimation { duration: Theme.motionShort } }

    Icon {
      anchors.centerIn: parent
      kind: "folder"
      size: 18
      color: pickArea.containsMouse ? Theme.accent : Qt.alpha(Theme.foreground, 0.9)
    }

    MouseArea {
      id: pickArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        if (Picker.busy) return
        var v = String(ConfigPanel.valueOf(root.defId) || "")
        if (root.def.picker === "dir") Picker.pickDir(root.defId, root.def.label, v)
        else Picker.pickFile(root.defId, root.def.label, v)
      }
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // ↺ Volver al valor de antes de abrir el panel
  // ══════════════════════════════════════════════════════════════════════════
  // Va a la IZQUERDA del control, no encima: encima taparía el control en las
  // filas estrechas y lo haría inusable. Se reserva su hueco siempre
  // (`visible: false`) para que la columna de controles NO salte al aparecer.
  Rectangle {
    id: restoreBtn
    x: root.stacked ? control.x : control.x - Theme.restoreW + 8
    y: root.stacked
      ? control.y + (control.height - height) / 2
      : (header.height - height) / 2
    width: Theme.touchTarget
    height: Theme.touchTarget
    radius: Theme.pill(width)
    visible: root.modified
    opacity: root.modified ? (restoreArea.containsMouse ? 1 : 0.8) : 0
    color: restoreArea.containsMouse ? Theme.accentMild : Theme.accentSoft
    Behavior on opacity { NumberAnimation { duration: Theme.motionMed } }
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }

    Icon {
      anchors.centerIn: parent
      kind: "arrow-counter-clockwise"
      size: 17
      color: Theme.accent
    }

    MouseArea {
      id: restoreArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: ConfigPanel.restore(root.defId)
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // El filete de una fila «sub»
  // ══════════════════════════════════════════════════════════════════════════
  // Los campos del formulario IPv4 son filas HERMANAS de su perfil, no hijas:
  // van justo detrás de la fila que los abre (ver `ConfigPanel._rebuildDevices`).
  // La primera de ellas («Método IPv4») lleva `subTop` y pinta este filete en su
  // borde de arriba para separar la cabecera del perfil de sus campos. Sin él,
  // «Nombre de la red» y «Método IPv4» se leían como dos ajustes seguidos.
  //
  // El margen es el `sideInset` de la cabecera, así que el filete empieza donde
  // empieza el texto y no toca los bordes de la tarjeta.
  Rectangle {
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.sideInset
    anchors.rightMargin: root.sideInset
    height: Theme.hairline
    visible: root.subTop
    color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
  }
}
