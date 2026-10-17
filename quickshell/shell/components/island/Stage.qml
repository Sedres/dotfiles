import QtQuick

// Peldaño escalonado para el contenido del LockSurface: cada bloque del
// layout se compone (opacity + un leve scale) de forma escalonada al entrar,
// en vez de fundir todo el contenido a la vez.
//
//   `pop`   → lo dispara el surface (true = hay que componer este bloque).
//   `exit`  → true mientras se desbloquea: apaga el bloque junto a los demás.
//   `delay` → ms de retraso de la composición respecto al `pop`.
Item {
  id: root

  property bool pop: false      // true = hay que componer este bloque
  property bool exit: false     // true = desbloqueando, apagar
  property int delay: 0         // ms de retraso de la composición
  property bool _on: false      // interno: el bloque ya está compuesto

  width: parent ? parent.width : 0
  height: childrenRect.height

  opacity: (!root.exit && root._on) ? 1 : 0
  scale: root._on ? 1 : 0.94

  Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
  Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

  onPopChanged: { if (root.pop) goTimer.start() }

  Timer {
    id: goTimer
    interval: root.delay
    onTriggered: root._on = true
  }
}