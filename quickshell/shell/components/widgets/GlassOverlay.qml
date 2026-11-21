import QtQuick
import Qt5Compat.GraphicalEffects
import qs.services

// Capa visual de CRISTAL LÍQUIDO.
//
// Se coloca como PRIMER hijo de una superficie que ya tiene relleno y borde
// (la cápsula del island, una burbuja, la barra) y pinta encima del relleno
// pero debajo del contenido: un degradado de luz, dos filos de 1 px y un
// reflejo radial que sigue al ratón. No es un contenedor: los hijos de la
// superficie siguen siendo suyos.
//
// ── Por qué así y no con blur ───────────────────────────────────────────────
// El blur real del compositor (ext-background-effect-v1) sólo admite regiones
// rectangulares, así que detrás de una cápsula redondeada asomarían las
// esquinas cuadradas del difuminado. El aspecto de cristal se construye,
// como en rosa, con lo que sí se puede dibujar dentro de la silueta: tinte
// translúcido, degradado de luz, filo claro y un reflejo que se mueve con el
// puntero. El blur de niri queda como extra opcional en IslandWindow
// (`Settings.glassBlur`), recortado a la silueta.
//
// OJO con el degradado: va en un Rectangle CON `radius`, no en un rectángulo
// a pelo. `clip` de Qt Quick recorta al rectángulo exterior, no a las esquinas
// redondeadas, así que un degradado cuadrado se saldría por las cuatro
// esquinas de la píldora (y del disco de las burbujas) como un halo claro.
// Poniendo el `radius` en el propio Rectangle, el degradado se dibuja ya
// recortado por la silueta.
//
// Nada de esto se pinta con `Settings.glassActive` apagado.
Item {
  id: root

  // Radio de la superficie, para que el degradado y los filos sigan la
  // silueta. Las burbujas pasan `width / 2`; la cápsula, su radio animado.
  property real cornerRadius: 0
  // Alfa extra del brillo superior y de la sombra inferior. Salen de
  // Settings para que los mandos del tema tengan efecto también aquí.
  property real sheen: Settings.glassHighlight
  property real shade: 0.08
  // Reflejo que sigue al ratón. Se apaga en superficies que no se tocan.
  property bool specular: true

  visible: Settings.glassActive

  // Mientras la superficie cambia de tamaño (morph del lanzador, la barra…), la
  // posición del puntero dentro de ella queda desfasada hasta el siguiente
  // movimiento del ratón, y la gota saltaría de sitio. Se oculta durante el
  // cambio y vuelve cuando la forma ya está asentada.
  onWidthChanged: settle.restart()
  onHeightChanged: settle.restart()
  Timer {
    id: settle
    interval: 300
  }

  // ── Cuerpo de cristal ────────────────────────────────────────────────────
  // Arriba el cristal coge luz y abajo se apaga: es lo que separa «cristal»
  // de «rectángulo con alfa». El tinte del acento va en la parte alta, muy
  // diluido, para que el tema se note sin teñir el texto.
  Rectangle {
    id: body
    anchors.fill: parent
    radius: root.cornerRadius
    antialiasing: true

    gradient: Gradient {
      GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, root.sheen) }
      GradientStop { position: 0.20; color: Settings.glassTintColor }
      GradientStop { position: 0.55; color: "transparent" }
      GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, root.shade) }
    }
  }

  // ── Filo superior ────────────────────────────────────────────────────────
  // Una línea horizontal que se desvanece en los extremos. Sin ella, el
  // borde de 1 px se lee plano; con ella, el canto superior parece coger la
  // luz de la pantalla. Se acorta por los lados para no salirse del radio.
  Rectangle {
    anchors.top: body.top
    anchors.topMargin: 1
    anchors.horizontalCenter: body.horizontalCenter
    width: Math.max(0, body.width - root.cornerRadius * 1.8)
    height: 1
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0.0; color: "transparent" }
      GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, root.sheen * 2.4) }
      GradientStop { position: 1.0; color: "transparent" }
    }
  }

  // ── Filo inferior ────────────────────────────────────────────────────────
  // El contraluz: una sombra fina que asienta la superficie. Sin esto el
  // cristal parece flotar sin peso.
  Rectangle {
    anchors.bottom: body.bottom
    anchors.bottomMargin: 1
    anchors.horizontalCenter: body.horizontalCenter
    width: Math.max(0, body.width - root.cornerRadius * 1.8)
    height: 1
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0.0; color: "transparent" }
      GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.26) }
      GradientStop { position: 1.0; color: "transparent" }
    }
  }

  // ── Reflejo que sigue al ratón ───────────────────────────────────────────
  // Una gota de luz radial que se coloca donde está el puntero. Es el detalle
  // que hace que el cristal parezca líquido: la luz se mueve con uno. Sólo se
  // pinta al pasar por encima; en reposo no cuesta nada.
  HoverHandler {
    id: pointer
    enabled: root.specular
  }

  Item {
    id: blobHost
    anchors.fill: body
    clip: true
    // El `clip` recorta al rectángulo, no a las esquinas: sin esta máscara la
    // gota de luz asomaría por la esquina de la píldora al acercar el ratón a
    // los extremos. La máscara es la misma silueta redondeada del cuerpo.
    layer.enabled: blob.opacity > 0.01
    layer.effect: OpacityMask {
      maskSource: Rectangle {
        width: blobHost.width
        height: blobHost.height
        radius: root.cornerRadius
        antialiasing: true
      }
    }

    Canvas {
      id: blob
      // La gota se limita a ~360 px aunque la superficie sea la barra a todo
      // lo ancho: si no, el Canvas de una barra de 1920 px mediría 1728×1728
      // (12 MB) y se repintaría entero al mover el ratón, para una luz que
      // nunca pasa de un par de cientos de píxeles.
      width: Math.min(360, Math.max(root.width, root.height) * 0.9)
      height: width
      x: (pointer.hovered ? pointer.point.position.x : root.width / 2) - width / 2
      y: (pointer.hovered ? pointer.point.position.y : root.height / 2) - height / 2
      opacity: pointer.hovered && !settle.running ? 1 : 0

      Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
      // Sin animar la posición: la gota va pegada al puntero y se mueve con la
      // superficie al mismo ritmo. Con un Behavior de 220 ms se quedaba atrás
      // cada vez que la shell se deslizaba.

      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var r = width / 2
        if (!isFinite(r) || r <= 0) return
        var g = ctx.createRadialGradient(r, r, r * 0.05, r, r, r)
        g.addColorStop(0.0, Qt.rgba(1, 1, 1, 0.10))
        g.addColorStop(0.40, Qt.rgba(1, 1, 1, 0.035))
        g.addColorStop(1.0, Qt.rgba(1, 1, 1, 0.0))
        ctx.fillStyle = g
        ctx.fillRect(0, 0, width, height)
      }
    }
  }

  // ── Filo nítido ──────────────────────────────────────────────────────────
  // El degradado cubre el borde de la superficie; se vuelve a pintar encima
  // para que el canto siga leyéndose como una línea, no como una franja.
  Rectangle {
    anchors.fill: body
    radius: root.cornerRadius
    antialiasing: true
    color: "transparent"
    border.width: 1
    border.color: Settings.glassEdge
  }
}
