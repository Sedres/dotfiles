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

  property var def: null

  // Dentro de una tarjeta de grupo la fila no pinta su propia superficie: la
  // del grupo. Afuera, sí, y con el hover como realce.
  property bool grouped: false
  readonly property bool numeric: root.def && (root.def.type === "int" || root.def.type === "float")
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
  readonly property int minHeight: Theme.rowMinHeight
  height: root.stacked
    ? labelBlock.implicitHeight + Theme.stackGap + Theme.sliderH + Theme.stackPadY * 2
    : Math.max(root.minHeight, labelBlock.implicitHeight + 32)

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

  onDefIdChanged: {
    root.def = ConfigPanel.defById(root.defId)
    Qt.callLater(root._sync)
  }
  Component.onCompleted: {
    root.def = ConfigPanel.defById(root.defId)
    root._sync()
  }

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
    height: parent.height - 28
    radius: Theme.pill(width)
    anchors.left: parent.left
    anchors.leftMargin: root.grouped ? Theme.cardPadX - 10 : 8
    anchors.verticalCenter: parent.verticalCenter
    color: Theme.accent
    opacity: root.modified ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.motionMed } }
  }

  readonly property bool modified: ConfigPanel.isModified(root.defId)

  // ══════════════════════════════════════════════════════════════════════════
  // La etiqueta
  // ══════════════════════════════════════════════════════════════════════════
  Column {
    id: labelBlock
    anchors.left: parent.left
    anchors.leftMargin: root.sideInset
    // `Theme.restoreW` y no un número escrito aquí: este margen y el cálculo de
    // `controlW` comparten el hueco del ↺, así que no pueden descuadrarse.
    anchors.right: root.stacked ? parent.right : control.left
    anchors.rightMargin: root.stacked ? root.sideInset : Theme.restoreW
    anchors.top: root.stacked ? parent.top : undefined
    anchors.topMargin: root.stacked ? Theme.stackPadY : 0
    anchors.verticalCenter: root.stacked ? undefined : parent.verticalCenter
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
  MouseArea {
    id: rowArea
    anchors.fill: parent
    hoverEnabled: true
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
    height: Math.min(parent.height, Theme.sliderH)
    y: root.stacked
      ? labelBlock.y + labelBlock.height + Theme.stackGap
      : (parent.height - height) / 2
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
    // Sin respuesta de la shell no se dice nada: se deja la línea vacía en vez de
    // escribir un estado de mentira.
    if (!root.def || !Devices.cargado) return ""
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

  // ── string ──
  TField {
    id: fieldCtl
    anchors.verticalCenter: parent.verticalCenter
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

  // Botón de carpeta: abre el selector del sistema. Va AL LADO del campo, nunca
  // encima. Estaba anclado con 4 px de margen, o sea dentro del campo: el icono
  // se pintaba encima de la píldora y de su borde redondeado.
  Rectangle {
    id: pickBtn
    anchors.right: control.right
    anchors.verticalCenter: parent.verticalCenter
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
      : (parent.height - height) / 2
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
}
