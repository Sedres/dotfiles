import QtQuick

// Galón de dos trazos: la flecha de "queda algo por aquí" (las del scroll del
// vistazo). Se dibuja con dos cápsulas cruzadas en lugar de con un glifo: el
// pictograma depende de la fuente y este tiene que salir siempre igual, y además
// así el trazo fino con la punta redondeada encaja con el resto (los filetes y
// los puntos de la isla).
//
// Apunta ABAJO. Para que apunte arriba se gira el Item que lo contiene (rotación
// 180), que es lo que hace el scroll del vistazo con la flecha de arriba.
Item {
  id: root

  property color color: "#ffffff"

  // Medidas: la geometría de los dos brazos sale de la caja de arriba (9.2×5.4)
  // y de que se crucen en la punta de abajo, en el centro (4.6, 4). Cada brazo
  // es una cápsula de 5×1.4 con las puntas redondeadas, girada 45°: su centro
  // queda en (2.73, 2.19) y (6.47, 2.19), y de ahí el x/y de cada rectángulo.
  implicitWidth: 9.2
  implicitHeight: 5.4

  Rectangle {
    x: 0.23
    y: 1.49
    width: 5
    height: 1.4
    radius: 0.7
    rotation: 45
    color: root.color
  }

  Rectangle {
    x: 3.77
    y: 1.49
    width: 5
    height: 1.4
    radius: 0.7
    rotation: -45
    color: root.color
  }
}
