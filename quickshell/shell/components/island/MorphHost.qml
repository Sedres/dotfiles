import QtQuick

// Huésped de un contenido del island: fundido + escala al entrar/salir.
//
// Los diez contenidos del pill (ChronoPanel, RecordPanel, PowerMenu…) repetían
// el mismo `visible`/`opacity`/`scale` con los mismos dos Behaviors y solo
// cambiaba el predicado. Aquí vive la animación una vez; el predicado lo pone
// quien instancia (`active`). El lanzador NO lo usa: su contenido va ligado a
// `panelOpen` y a su propia geometría (crece desde el borde inferior).
Item {
  id: root

  required property bool active

  visible: root.active
  opacity: root.active ? 1 : 0
  scale: root.active ? 1 : 0.95
  Behavior on opacity { NumberAnimation { duration: 150 } }
  Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
}
