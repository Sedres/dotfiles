pragma Singleton

import Quickshell
import QtQuick

import qs.services

// Reloj del sistema compartido por toda la shell.
// Formatea la hora con el formato configurado en Settings.clockFormat.
// Los guards evitan asignar undefined si la fecha aún no está lista al arrancar.
Singleton {
  id: root

  readonly property string time:
    clock.date ? Qt.formatDateTime(clock.date, Settings.clockFormat) : "--:--"

  readonly property string timeShort:
    clock.date ? Qt.formatDateTime(clock.date, "hh:mm") : "--:--"

  readonly property string date:
    clock.date
      ? Qt.formatDate(clock.date, Qt.locale().dateFormat(Locale.LongFormat))
      : ""

  readonly property string dateShort:
    clock.date ? Qt.formatDate(clock.date, "dddd, d MMMM") : ""

  SystemClock {
    id: clock
    precision: SystemClock.Minutes
  }
}