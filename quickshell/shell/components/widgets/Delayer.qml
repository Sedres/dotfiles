import QtQuick

// Retardo con `restart()`/`cancel()` para auto-ocultados (OSD, banners).
//
// REGLA: `Delayer` apaga cosas (el OSD se esconde solo) y `Timer` repite cosas
// (ticks, reintentos de watcher, sondeos). Los dos funcionan; la diferencia es
// la intención que se lee en el uso: un `Timer` con `repeat: false` para
// esconder el OSD se lee como un sondeo, y un `Delayer` para reintentar un
// watcher se lee como un apagado.
Item {
  id: root

  property int threshold: 1000
  signal done

  NumberAnimation {
    id: anim
    duration: root.threshold
    from: 1
    to: 0
    onFinished: root.done()
  }

  function start(): void { anim.start() }
  function restart(): void { anim.restart() }
  function cancel(): void { anim.stop() }
}