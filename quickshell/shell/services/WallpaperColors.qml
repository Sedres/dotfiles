pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Los colores del escritorio sacados del fondo de pantalla.
//
// ══════════════════════════════════════════════════════════════════════════
// QUÉ HACE Y QUÉ NO
// ══════════════════════════════════════════════════════════════════════════
//
// Del esquema de Material que matugen calcula a partir de la imagen se toman
// SOLO tres colores, y cada uno con el papel que le corresponde de verdad:
//
//   texto     <- on_surface
//   acento    <- primary
//   atenuado  <- outline
//
// El fondo NO se toca, y no por prudencia sino porque el negro puro es una
// decisión ya tomada: `surface` de esa imagen lo dejaría en #141318, un casi
// negro con el matiz del fondo. Tintar el escritorio entero es la forma bonita
// de que ninguna superficie quede neutra; aquí el negro se queda.
//
// Y el atenuado NO es `on_surface_variant` (#cac4cf), que es el papel del texto
// secundario legible y deja plana la jerarquía —el texto atenuado y el normal se
// leerían casi igual—, ni `outline_variant` (#48454e), que es un gris de borde y
// no se lee. `outline` (#938f99) sí es el tono que había, y es lo que hace que
// esto parezca un retoque y no un cambio de paleta.
//
// ══════════════════════════════════════════════════════════════════════════
// POR QUÉ MATUGEN Y NO LA CUENTA AQUÍ
// ══════════════════════════════════════════════════════════════════════════
//
// La elección del color, el paso a tonal y el reparto de los papeles los hace la
// biblioteca de Material (Material Color Utilities), la misma que usa Android
// para sus colores dinámicos y la que dice la documentación de M3. Es lo único
// que hace que esto sea el esquema de Material y no una aproximación con
// fórmulas escritas en un archivo QML.
//
// ══════════════════════════════════════════════════════════════════════════
// LOS ARGUMENTOS, Y POR QUÉ ESOS
// ══════════════════════════════════════════════════════════════════════════
//
//   --json hex      que escupa el esquema, y no un archivo por plantilla
//   --mode dark     el escritorio es oscuro. Es el valor por defecto de matugen,
//                   pero va escrito: si algún día cambia, que no cambie a
//                   «sabiote por la espalda». Los otros dos que acepta son `light`
//                   y `smart`, y los dos sirven para un escritorio claro, que no
//                   es este: con el fondo en negro puro, texto claro es lo único
//                   que se lee.
//   --type          QUÉ TANTO SE ATREVE. Ajust del panel, dos opciones; la tabla
//                   entera de matugen y por qué se descartaron siete está más
//                   abajo, en tipos.
//   --source-color-index /
//   --prefer        DE QUÉ COLOR TIRA. Ajust del panel. Sin terminal —y aquí no
//                   la hay nunca— matugen se para a preguntar cuando la imagen
//                   tiene varios candidatos, y desde un botón eso es un cuelgue;
//                   de ahí que siempre lleve una respuesta escrita. La de partida
//                   NO es un `--prefer` sino `--source-color-index 0`: el color
//                   que la propia Material considera DOMINANTE. Los cuatro
//                   `--prefer` quedan como opciones a mano (ver abajo).
//
// Ojo con `--prefer`, porque no es lo que parece: no elige «el color más
// claro» sino CUÁL de los colores de la imagen se usa, y eso cambia el MATIZ
// del acento, no su intensidad. Y cada uno es un EXTREMO —el brillo más alto, el
// más claro, el más oscuro, el más saturado—, así que en una foto con un brillo
// casi gris se lo lleva: en el Luffy (blanco, negro, morado y gris) `value`
// cogía un gris clarísimo con un pelín de cian —su brillo más alto— y el esquema
// subía ese tinte a cian, cuando el color real de la foto es el morado. Por eso
// el de partida no es ninguno de los cuatro sino el DOMINANTE, que es el primero
// que pone Material (`--source-color-index 0`) y el que en el Luffy da el morado.
//
// Los cuatro `--prefer` siguen ahí para elegir a mano, y son cuatro matices
// distintos para la misma foto: en el cerezo `value` acierta el rosa de los
// pétalos y `lightness` se va al oro del cielo; en `one-piece` `darkness` da
// naranja. Todos miden bien (contraste 12.3:1, croma 25-83) y ninguno da un gris
// sin color: elijes el que te gusta. La tabla de tipos (más abajo) está medida
// con `value`, que era el criterio de entonces.
//
// Con los de partida, `criatura.jpg` da texto #efdee0, acento #ffb1c1 y atenuado
// #9e8c8f.
//
// ══════════════════════════════════════════════════════════════════════════
// CUÁNDO SE LLAMA
// ══════════════════════════════════════════════════════════════════════════
//
// A mano, desde el botón del panel, y solo si Settings.colorsFromWallpaper está
// activo, cada vez que cambia el fondo (Wallpapers). Nunca por su cuenta: los
// colores son un gusto, y un fondo que se cambia por su foto no tiene por qué
// saber de antemano qué color de acento te gusta.
Singleton {
  id: root

  property string sourceFile: ""

  // ══════════════════════════════════════════════════════════════════════════
  // EL TIPO DE ESQUEMA
  // ══════════════════════════════════════════════════════════════════════════
  //
  // matugen trae nueve y no todos sirven para el acento de una foto. Medidos
  // sobre los fondos de esta máquina (croma en CIELAB, contraste sobre negro):
  //
  //   tonal-spot   el que se llevaba antes. Mantiene el MATIZ de la foto —195°
  //                en la luna, 18° en el gojo— con un croma sano de 25-36, y
  //                deja el texto casi gris (C* 2.3-7.5).
  //   vibrant      el de ahora. Mismo matiz, el doble de saturación: el acento
  //                pasa de #86d1e9 a #33d7ff en la luna. El contraste se
  //                mantiene en 12.3:1, que es lo que importa. El precio es que
  //                el texto se tiñe: el croma del texto del gojo sube de 7.5 a
  //                11.6, y 11.6 ya se nota como un texto cálido.
  //   expressive   el que suena más bonito y NO es el que hay. Cambia el matiz
  //                a propósito: acento amarillo a 50° sobre la foto azul de la
  //                luna, azul a 236° sobre la naranja del gojo.
  //   content      acento gris sin color (C* 5.3 en la luna). Sin acento.
  //   fidelity     igual que content, y por el mismo motivo.
  //   neutral      desatura a propósito. Se pierde la foto.
  //   monochrome   blanco. rainbow y fruit-salad giran el matiz. Los tres
  //                descartan el color de la imagen.
  //
  // O sea: para «que el escritorio se parezca a mi foto» solo sirven
  // `tonal-spot` y `vibrant`, y se diferencian en cuánto se atreve el acento.
  //
  // Se ofrecen dos y no uno porque el salto entre ellos NO es uniforme, y eso se
  // midió en los 13 fondos: `vibrant` cambia el acento en 8 de 13, y cuando
  // cambia va de +2.0 a +17.7 de croma. En las montañas apenas se nota; en la
  // luna y en One Piece el acento se vuelve otro color. Dos fotos que tú
  // llamarías igual de coloridas dan intensidades distintas, así que esto no es
  // «más color» sino una apuesta: en algunas fotos queda mucho mejor y en otras
  // estorba. Por eso es un ajuste y no una constante.
  //
  // El precio de `vibrant` es siempre el mismo y no es de/free: el texto se tiñe
  // un poco más en los TRECE fondos (croma +2.4 a +4.1), nunca hacia gris.
  readonly property var tipos: ({ "tonal-spot": "De la foto", "vibrant": "Vivo" })
  // El tercer valor de matugen, `expressive`, queda fuera a propósito y no por
  // olvido: gira el matiz lejos de la foto, que es justo lo contrario de lo que
  // se le pide a este servicio. Está en la tabla de arriba.
  //
  // «El color del fondo» es el de partida y NO es un `--prefer`: pide el color
  // DOMINANTE de la imagen. Los otros cuatro sí son los `--prefer` de matugen,
  // para quien quiera forzar un extremo a mano.
  readonly property var prefers: ({
    "dominant": "El color del fondo",
    "value": "Lo que más se ve",
    "lightness": "Lo más claro de la foto",
    "darkness": "Lo más oscuro de la foto",
    "saturation": "Lo más colorido"
  })

  // ══════════════════════════════════════════════════════════════════════════
  // LAS IMÁGENES SIN COLOR
  // ══════════════════════════════════════════════════════════════════════════
  //
  // El problema: cuando la imagen no trae ningún color saturado —un fondo en
  // blanco y negro, un logo—, matugen no se queda sin nada: tira de un color de
  // reserva que trae escrito, un azul (#4285f4), y de ahí sale un acento azul que
  // no tiene NADA que ver con el fondo. Es exactamente lo que no puede pasar: si
  // el fondo es blanco y negro, el acento tiene que ser blanco y negro, no azul.
  //
  // De los tipos de matugen solo `scheme-smart` se adapta a eso: con imagen de
  // color devuelve su color —igual que `tonal-spot`, que es el que está puesto—
  // y con una imagen sin color se queda en blanco. Así que el cálculo va en dos
  // pasos: primero corre `scheme-smart`, y
  //
  //   - si su acento es neutro, la imagen no tenía color: se aplica ese esquema
  //     neutro y ya está (un solo paso);
  //   - si tiene color, se vuelve a correr con el tipo que eligió el usuario, que
  //     es el que manda siempre que haya color del que sacarlo.
  //
  // El croma del acento es la diferencia entre su canal más alto y el más bajo:
  // blanco (#ffffff) da 0 y las imágenes con color dan 20 y pico o más, así que
  // el umbral de 8 no deja dudas por ningún lado.
  property int umbralNeutro: 8

  // Un valor que no sea de la lista se cambia por el de partida, en vez de
  // pasárselo a matugen y que salga con código 2 y un error en inglés. Un
  // `settings.json` editado a mano no puede dejar el escritorio sin colores.
  function tipoSeguro(v: string): string {
    return tipos.hasOwnProperty(String(v)) ? String(v) : "tonal-spot"
  }

  function preferSeguro(v: string): string {
    return prefers.hasOwnProperty(String(v)) ? String(v) : "dominant"
  }

  // El criterio, en los argumentos que entiende matugen. «El color del fondo» no
  // es un `--prefer`: se le pide a matugen el color DOMINANTE de la imagen
  // (`--source-color-index 0`, el ranking de Material), que es el que de verdad
  // la representa. Los cuatro `--prefer` son extremos y van tal cual.
  function _mandoCriterio(): var {
    var v = root.preferSeguro(root.schemePrefer)
    return v === "dominant" ? ["--source-color-index", "0"] : ["--prefer", v]
  }

  // Para el IPC y para el panel, que preguntan qué está puesto.
  readonly property string schemeType: Settings.colorSchemeType
  readonly property string schemePrefer: Settings.colorSchemePrefer

  // Qué está pasando ahora mismo. El botón del panel mira `running` para saber
  // si puede volver a darle, y `lastError` es lo que aparece si algo falla:
  // matugen no instalado, fondo ilegible, esquema que no se entiende.
  //
  // `lastError` es de solo lectura y `_error` el que se escribe: los avisos
  // vienen de sitios distintos —el proceso, que no haya fondo, el JSON raro— y
  // ninguno debe poder tapar a otro. Dentro de un mismo paso sí se sustituyen,
  // que es lo único que cambia.
  readonly property string lastError: root._error
  property bool running: false
  readonly property string matugenTty: Quickshell.env("HOME") + "/.local/bin/matugen-tty"
  property bool _pendiente: false
  property bool _pendienteForce: false
  property string _error: ""
  property string _out: ""

  // En qué paso va el cálculo. El primero (`scheme-smart`) sirve además para
  // saber si la imagen tiene color; el segundo, solo si lo tiene, aplica el tipo
  // que eligió el usuario.
  property string _fase: ""
  // La última vez el acento salió neutro (imagen sin color). Solo cambia el
  // resumen que se enseña debajo del botón.
  property bool _neutro: false

  // Qué se aplicó en la última vez, para el IPC: `texto=#e6e1e9 · acento=#ccbdff ·
  // atenuado=#938f99`. El punto medio de separador es a propósito: el IPC se
  // separa por espacios y este resumen se enseña tal cual debajo del botón, así
  // que con espacios se partía en trozos al leerlo por fuera y sin ellos quedaba
  // como tres palabras pegadas.
  property string report: ""

  // Fin de un cálculo, sea con éxito o con error. Si durante el cálculo llegó
  // otra petición, se lanza ahora con la configuración que haya en ese momento.
  function _terminar(): void {
    root.running = false
    if (!root._pendiente) return
    var fuerza = root._pendienteForce
    root._pendiente = false
    root._pendienteForce = false
    root.apply(fuerza)
  }

  // ── Aplicar ─────────────────────────────────────────────────────────────────
  // Devuelve enseguida: matugen tarda medio segundo en leer la imagen, y leer un
  // JPEG entero no es cosa de un clic. Quien llama se entera por `running`, por
  // `lastError` y por `report`.
  //
  // `force` lo usa el botón del panel, que funciona tenga el interruptor como
  // tenga; el enganche al cambio de fondo pasa sin él y solo se mueve si el
  // interruptor está activo.
  function apply(force: bool): void {
    if (root.running) {
      // Ya hay un cálculo en marcha: se apunta la petición y se atiende al
      // terminar. Antes se descartaba, y un cambio de fondo o de tema durante
      // el cálculo dejaba la paleta de la imagen anterior.
      root._pendiente = true
      root._pendienteForce = root._pendienteForce || force
      return
    }
    if (!force && !Settings.colorsFromWallpaper) return

    // El fondo que de verdad está en pantalla (swaybg) manda sobre el que
    // recuerda `Settings`: si no coinciden, la paleta tiene que salir de la
    // imagen que se ve, no de la última que se persistió.
    var fondo = String(Wallpapers.current || Settings.wallpaper || "")
    if (fondo === "") {
      root._error = "No hay ningún fondo puesto"
      return
    }

    root._error = ""
    root._out = ""
    root._neutro = false
    // El resumen viejo se borra al empezar. Si no, un fallo que no llegara a
    // poner `_error` —o que se colara entre medias— dejaría `state` contestando
    // con los colores de la vez ANTERIOR, que es la peor forma de mentir: lo que
    // se enseñaría pareciese recién hecho.
    root.report = ""
    root.running = true
    root.sourceFile = fondo
    sonda.command = ["which", "matugen"]
    sonda.running = true
  }

  // ══════════════════════════════════════════════════════════════════════════
  // LOS MANDOS
  // ══════════════════════════════════════════════════════════════════════════
  //
  // Van sobre los dos ajustes, no sobre el fondo. Es lo que hace falta para poder
  // PROBAR: cambiar el estilo con la misma foto puesta es la única forma de ver si
  // el acento nuevo le sienta bien a esa foto; si solo se recalculara al cambiar el
  // fondo, habría que buscar otra imagen para comparar, y no siempre se puede.
  //
  // Los dos van sin `force` y por tanto con el interruptor de «Seguir al fondo» de
  // por medio: si lo tienes apagado y cambias el estilo, no se calcula nada. Es lo
  // coherente —apagado significa que los colores son los tuyos— pero «cambié el
  // estilo y no pasó nada» con el interruptor apagado es la duda más probable de
  // quien lo intente, así que la fila del panel lo dice junto al mando.
  //
  // El tercer enganche, al INTERRUPTOR, faltaba, y era el que más dolía: encender
  // «Seguir al fondo» no calculaba nada. No había ningún `Connections` que lo
  // escuchara, así que había que cambiar de fondo o darle al botón para que
  // pasara algo, que es justo lo contrario de lo que dice un interruptor que
  // estás encendiendo. Se arregla con el mismo `apply(false)` y sin tocar nada
  // más, porque el guardia de `apply` ya distingue las dos direcciones: al
  // ENCENDER está activo y calcula, y al APAGAR no calcula y los colores se
  // quedan como están, que es lo único razonable.
  //
  // También arregla el arranque, y por el mismo motivo: `Settings` nace con
  // `colorsFromWallpaper` en falso y lo lee del fichero un instante después. Sin
  // este enganche, el del fondo (`Wallpapers`) saltaría en el momento en que el
  // ajuste aún valía «no» y no calcularía nada; con él, salta cuando pasa a «sí».
  Connections {
    target: Settings
    function onColorSchemeTypeChanged() { root.apply(false) }
    function onColorSchemePreferChanged() { root.apply(false) }
    function onColorsFromWallpaperChanged() { root.apply(false) }
  }

  // ── Las ventanas de niri ────────────────────────────────────────────────────
  // Si el ajuste `niriColorsFromWallpaper` está puesto, el acento que acaba de
  // salir se lleva también a los bordes y al anillo de foco de niri (layout.kdl)
  // y se recarga el compositor. Lo hace un script y no el panel porque el panel
  // no está siempre en marcha; la shell sí.
  //
  // Al APAGAR el ajuste no se hace nada: niri se queda con los colores que
  // tenga, igual que «Seguir al fondo» apagado no repinta la shell. Así el
  // interruptor no machaca lo que hay cuando lo quitas.
  //
  // Va sobre el ACENTO y no sobre «aplicar»: da igual de dónde salga —de la
  // imagen o de la ficha de color del panel—, el acento es el acento, y si el
  // ajuste está puesto las ventanas deben seguirlo.
  readonly property string niriPaletteScript: Quickshell.shellPath("scripts/niri-palette.sh")

  function _aplicarANiri(): void {
    if (!Settings.niriColorsFromWallpaper) return
    var hex = Settings.accent.toString()
    if (hex === "") return
    Quickshell.execDetached([root.niriPaletteScript, hex])
  }

  Connections {
    target: Settings
    function onAccentChanged() { root._aplicarANiri() }
    function onNiriColorsFromWallpaperChanged() { root._aplicarANiri() }
  }

  // Antes de lanzarlo, que aparezca. No es por cortesía: si el binario no está,
  // Quickshell deja el proceso sin arrancar y no dispara `exited` NUNCA, así que
  // el `running` se quedaba en true para siempre y el botón del panel se
  // colgaba en «Calculando…» hasta su propio tope de 12 s. Con la sonda, el
  // fallo sale en un milisegundo y con su mensaje.
  //
  // El criterio es el CÓDIGO DE SALIDA y no su salida por pantalla: entre
  // `streamFinished` y `exited` no hay orden garantizado, y una sonda que leyera
  // la ruta del texto podría verla vacía en un proceso de dos milisegundos y
  // declarar que matugen no está instalado cuando sí lo está.
  Process {
    id: sonda
    onExited: (code, status) => {
      if (code !== 0) {
        root._terminar()
        root._error = "Matugen no está instalado (sudo pacman -S matugen)"
        return
      }
      // Primer paso: `scheme-smart`. Es el único tipo que se queda neutro cuando
      // la imagen no tiene color, así que además de calcular sirve para enterarse
      // de si hay color. Si lo hay, `gen` vuelve a correr con el tipo del usuario
      // (ver su `onExited`).
      root._fase = "smart"
      gen.command = [root.matugenTty, "image", root.sourceFile,
                     "--json", "hex",
                     "--mode", "dark",
                     "--type", "scheme-smart"].concat(root._mandoCriterio())
      gen.running = true
    }
  }

  // El esquema llega por `stdout` y el fallo por `stderr`, y los dos pueden
  // aparecer en cualquier orden: por eso la salida se guarda en `_out` y se lee
  // en `exited`, que sí llega el último. Leerla en `streamFinished` hacía el
  // trabajo a medias si el error salía después.
  Process {
    id: gen

    stdout: StdioCollector {
      onStreamFinished: root._out = this.text
    }
    stderr: StdioCollector {
      // El fallo de matugen llega en inglés y con su propio formato («The file
      // extension ".json" was not recognized as an image format»). Eso NO se
      // enseña: se deja en el log de la shell, que es donde se busca cuando hay
      // que averiguar qué pasó, y en el panel solo se dice qué pasó, en su
      // idioma. Un error en inglés dentro de una ventana en castellano es un
      // descuido que no se ve hasta que ocurre.
      onStreamFinished: {
        var t = this.text.trim()
        if (t === "") return
        console.warn("matugen:", t.split("\n")[0])
        root._error = "Matugen no ha podido leer ese fondo"
      }
    }

    onExited: (code, status) => {
      if (root._error !== "") {
        root._terminar()
        return
      }
      if (root._out.trim() === "") {
        root._terminar()
        root._error = "Matugen no está instalado (sudo pacman -S matugen)"
        return
      }
      if (code !== 0) {
        root._terminar()
        console.warn("matugen terminó con el código", code)
        root._error = "Matugen ha fallado sin decir por qué"
        return
      }
      var col = root._colores(root._out)
      if (!col) {
        root._terminar()
        return
      }
      if (root._fase === "smart") {
        // Primer paso: ¿tiene color la imagen? Si no la tiene, el propio esquema
        // smart ya es el neutro que se busca y se aplica tal cual.
        if (root._sinColor(col)) {
          root._neutro = true
          root._aplicar(col)
          return
        }
        // Tiene color: se vuelve a preguntar, ahora con el tipo del usuario.
        root._fase = "tipo"
        root._out = ""
        gen.command = [root.matugenTty, "image", root.sourceFile,
                       "--json", "hex",
                       "--mode", "dark",
                       "--type", "scheme-" + root.tipoSeguro(root.schemeType)]
                        .concat(root._mandoCriterio())
        gen.running = true
        return
      }
      root._neutro = false
      root._aplicar(col)
    }
  }


  // Extrae el objeto `colors` del JSON de matugen. Devuelve null y deja el motivo
  // en `_error` si el texto no es un esquema utilizable.
  function _colores(txt: string): var {
    var t = (txt || "").trim()
    if (t === "") {
      root._error = "Matugen no devolvió nada"
      return null
    }

    var obj
    try { obj = JSON.parse(t) } catch (e) {
      root._error = "Matugen no devolvió un esquema legible"
      return null
    }
    var c = obj ? obj.colors : null
    if (!c) {
      root._error = "El esquema no trae los papeles de Material"
      return null
    }
    return c
  }

  // ¿La imagen no tiene color? El primer paso corre `scheme-smart`, que es el
  // único tipo que se adapta: con una imagen de color devuelve su color (y este
  // paso solo sirve para enterarse), y sin color devuelve un acento neutro
  // —blanco— en vez del azul por defecto. Se mira el CROMA del acento, la
  // diferencia entre su canal más alto y el más bajo: #ffffff da 0 y las imágenes
  // con color dan 20 y pico o más.
  function _sinColor(c): bool {
    var papel = c["primary"]
    var tono = papel ? (papel.dark || papel.default) : null
    var col = tono ? String(tono.color) : ""
    if (!/^#[0-9a-fA-F]{6}$/.test(col)) return false
    var r = parseInt(col.substr(1, 2), 16)
    var g = parseInt(col.substr(3, 2), 16)
    var b = parseInt(col.substr(5, 2), 16)
    return (Math.max(r, g, b) - Math.min(r, g, b)) <= root.umbralNeutro
  }

  // Vuelca el esquema a los tres ajustes de la shell y escribe el resumen. Es el
  // final del cálculo, así que aquí se suelta `running`.
  function _aplicar(c): void {
    // Del papel de Material al ajuste de la shell. Los nombres del JSON van en
    // snake_case, que es como los escribe matugen, y el valor de cada papel es un
    // objeto con `dark`, `light` y `default`, cada uno a su vez un objeto con su
    // `color`: dos niveles, y el segundo es el que se lleva el color. Se pide el
    // de oscuro, que es el que está en juego.
    var mapa = [["foreground", "on_surface", "texto"],
                ["accent", "primary", "acento"],
                ["muted", "outline", "atenuado"]]
    var hechos = []
    for (var i = 0; i < mapa.length; i++) {
      var papel = c[mapa[i][1]]
      var tono = papel ? (papel.dark || papel.default) : null
      var col = tono ? tono.color : null
      if (!col) continue
      // matugen escribe `#rrggbb`, que es lo que la ficha de color del panel sabe
      // leer. Si algún día devolviera otra cosa, se corta aquí en lugar de
      // escribir un color que no existe.
      if (!/^#[0-9a-fA-F]{6}$/.test(String(col))) continue
      Settings.set(mapa[i][0], String(col))
      hechos.push(mapa[i][2] + "=" + String(col))
    }

    root._terminar()
    if (hechos.length === 0) {
      root._error = "El esquema no traía los tres colores"
      return
    }
    // El resumen dice CON QUÉ se calculó, no solo qué salió. Sin eso, el panel
    // enseña tres colores y no hay forma de saber si salieron de «Vivo» o de
    // «De la foto», y con doce combinaciones posibles esa duda es la primera.
    //
    // El rótulo es el de `tipos`/`prefers`, no el valor de matugen: en el panel
    // se ven esos nombres, y poner `vibrant` o `value` al lado de un desplegable
    // que dice «Vivo» sería dar dos nombres para lo mismo. Cuando la imagen no
    // tiene color el rótulo es «Neutro»: ahí no mandaron ni el estilo ni el
    // criterio.
    if (root._neutro) {
      root.report = hechos.join(" · ") + " (Neutro)"
      return
    }
    var estilo = tipos[schemeType] !== undefined ? tipos[schemeType] : String(schemeType)
    var criterio = prefers[schemePrefer] !== undefined ? prefers[schemePrefer] : String(schemePrefer)
    root.report = hechos.join(" · ") + " (" + estilo + ", " + criterio.toLowerCase() + ")"
  }
}