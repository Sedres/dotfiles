# Shell — Dynamic Island para niri

Shell para niri/Wayland construida con [Quickshell](https://quickshell.org) (0.3.1).
Inspirada en el estilo de macOS: una píldora (pill) negra puro flotante en la
parte superior de la pantalla que muestra la hora y que **se transforma en un
OSD** al cambiar el volumen o el brillo.

Estado actual (base mínima):

1. **El pill**: píldora con la hora (una por pantalla), con su espacio reservado
   en el compositor (las ventanas no se superponen con él; al expandirse, el
   island sale por encima de las ventanas sin empujarlas). En reposo enseña lo que
   esté pasando: la grabación, la cuenta o la hora. Al abrirlo con un clic se pone
   la hora para el rato que el panel está abierto, y al cerrarse vuelve a la que
   hubiera.
2. **OSD**: al cambiar volumen/brillo (teclas multimedia o `wpctl`/`brightnessctl`
   desde fuera) el pill se expande con un morph hacia un OSD estilo Android con
   **icono a la izquierda, barra gruesa en el centro y porcentaje a la derecha**,
   y se recoge solo a los ~2,4 s. El OSD anima su icono (glifos de icon-font,
   por defecto **Symbols Nerd Font**, los mismos que el panel de ajustes):
al abrir, el altavoz
entra girando y muestra **ondas según el volumen** (set `md`: altavoz con 0/1/2/3
ondas y X en silencio; `ph` con 1 onda <33 % y 2 ondas ≥33 %, **X roja en
silencio o al 0 %**); en el brillo el **sol cambia de glifo según el nivel
(`md` brightness_1..7, igual que el panel)** — y en `ph`/`fa` además gira media vuelta
(0→180° con el nivel) y crece al estilo de Ambxst (`Behavior` +
`OutQuart`, 300 ms: sin rebote ni quedar torcido); la barra se rellena y
descarga
suavemente.
3. **Banner de notificación**: al llegar una notificación el pill se morpha en un
   banner con el **icono de la app redondo (40 px)** y un **anillo de cuenta
   atrás** a su alrededor que se vacía en sentido horario durante la duración
   del banner; el anillo colorea según urgencia (acento = normal, **rojo =
   crítica**); se cierra solo, con un clic o al llegar otra cosa ("lo último
   gana").
4. **Menú de energía**: con `Mod+Shift+Q` el pill se transforma en un menú con
   botones para **apagar, reiniciar, suspender y bloquear**; no se cierra solo:
   con un clic fuera de la shell, `Mod+Shift+Q` otra vez, un botón o al llegar
   otra cosa.
5. **Selector de fondos**: con `Mod+Shift+W` el pill muestra un **carrusel
   horizontal** con buscador de los fondos de `~/Pictures/Wallpapers`; la
   centrada se aplica con `swaybg` (la elegida se recuerda y se reaplica al
   arrancar).
6. **Lanzador de aplicaciones**: con `Mod+Space` el pill **se parte en dos
   mitades** que salen disparadas hacia los **bordes izquierdo y derecho** de la
   pantalla, bajan por ellos hasta **abajo del todo**, se vuelven a juntar en
   el centro y el panel con **buscador + lista** de todas las apps instaladas
   se expande **desde abajo hacia arriba**; Enter abre la marcada. Al cerrar,
   **la animación inversa**: el panel se contrae hasta la píldora, se parte y
   las mitades **suben por los bordes** hasta reunirse **arriba**.
7. **Temporizador / cronómetro**: con `Mod+Shift+T` el pill muestra la **config**
   (sonido, modo, duración con tres cajas y presets) y al arrancar el panel se
   recoge y **el pill se pone la cuenta** (anillo de progreso + tiempo) en vez de
   la hora, y se queda ahí mientras la cuenta siga en marcha; con la cuenta ya en
   marcha, el mismo atajo abre el **control** (la
   cuenta, la barra arrastrable y reiniciar/pausar/cancelar). Es exactamente la
   misma forma que el grabador: config, cuenta y control, todo en el pill.
 8. **Grabador de pantalla**: con `Mod+Shift+R` el pill muestra la **config**
    (selector de modo, botón ancho para iniciar/seleccionar y ajustes de FPS/audio)
    y al iniciar el panel se recoge y **el
   pill se pone la cuenta** (punto rojo + tiempo) en vez de la hora, y se queda ahí
   mientras la grabación siga viva; la **rueda**
   anda por las tres caras del pill —grabación, temporizador y hora, en ese
   orden— hacia delante o hacia atrás según el gesto, contando el gesto entero y
   no sus eventos (con el touchpad un swipe son treinta). Con una grabación ya
   en marcha, el mismo atajo
   abre el **control** (la cuenta, el fichero y pausar/parar).
   Codifica en la GPU con `wf-recorder` (`h264_vaapi`), sin pasar por CPU —y una
   **ventana** la captura niri y la sigue (ver «Grabar una ventana»).

## Estructura

```
Shell/
├── shell.qml                      # Punto de entrada (island + los 2 IpcHandler)
├── README.md                      # Este documento
├── .gitignore                     # Excluye el binario compilado y __pycache__
├── components/
│   ├── island/                    # 38 ficheros: todo lo que se pinta en la isla
│   │   ├── IslandWindow.qml       # Ventana: zona exclusiva solo del pill
│   │   │                          #   + máscara de entrada (clic fuera del
│   │   │                          #   island pasa a las ventanas) + morph
│   │   ├── Island.qml             # Pill ⇄ OSD ⇄ notif ⇄ energía ⇄ fondos ⇄ lanzador
│   │   │                          #   y el `when:` de cada estado (fuente única)
│   │   │
│   │   │  # ── Superficies de un estado (el contenido que entra en el pill) ──
│   │   ├── QuickSettingsPanel.qml  # El panel de ajustes (el fichero más grande):
│   │   │                          #   vista "toggles" + sub-vistas wifi, bt,
│   │   │                          #   power, brillo, sonido, night, vpn, wired
│   │   │                          #   (cable) y red (IP estática/DHCP)
│   │   ├── SoundAppsCard.qml       # Mezclador por aplicación: una fila por app,
│   │   │                          #   con mute y volumen para todos sus streams
│   │   ├── SoundEndpointCard.qml   # Acordeón de salida/entrada con nivel y
│   │   │                          #   dispositivos seleccionables
│   │   ├── LauncherMenu.qml       # Buscador + lista de apps del lanzador
│   │   ├── WallpaperMenu.qml      # Buscador + carrusel de previsualizaciones
│   │   ├── WallpaperTile.qml      # Miniatura redondeada (OpacityMask)
│   │   ├── PowerMenu.qml          # Fila de botones del menú de energía
│   │   ├── ChronoPanel.qml        # Config del temporizador DENTRO del pill
│   │   │                          #   (presets, ±, modo, arrancar; foco + Keys)
│   │   ├── ChronoOptions.qml      # Control del temporizador, el OTRO contenido
│   │   │                          #   del mismo estado del pill: cuenta, Delay
│   │   │                          #   arrastrable, reiniciar/pausar/cancelar
│   │   ├── RecordPanel.qml        # Config del grabador: selector, acción ancha
│   │   │                          #   y zona de ajustes (foco + Keys)
│   │   ├── RecordOptions.qml      # Control del grabador, el OTRO contenido del
│   │   │                          #   mismo estado del pill: cuenta, fichero en
│   │   │                          #   escritura y pausar/parar (Phosphor)
│   │   ├── MediaPanel.qml         # Panel de medios (reproductor, portapapeles)
│   │   │
│   │   │  # ── Burbujas y caras del pill ──
│   │   ├── StatusBubble.qml       # La burbuja de estado: reloj, y al crecer, panel
│   │   ├── MediaBubble.qml        # Burbuja de medios (MPRIS) del pill
│   │   ├── WorkspaceOverview.qml   # Mini-mapa transitorio de los espacios de niri,
│   │   │                          #   DENTRO del pill (al cambiar de workspace)
│   │   ├── NotifHistory.qml       # Historial de la vista «hoy» (silenciar, borrar)
│   │   ├── NotifRing.qml          # Anillo circular de cuenta atrás (Canvas 2D, arc antialias)
│   │   ├── OsdIcon.qml            # Iconos Nerd Font dinámicos (ondas/sol)
│   │   │
│   │   │  # ── Vista «hoy» (reloj, carrusel, agenda) ──
│   │   ├── DateWheel.qml          # Carrusel de fechas = selector de día + su
│   │   │                          #   vistazo en el sitio (el cuadro que crece)
│   │   ├── CalendarCard.qml       # Banda del gestor (agenda o formulario)
│   │   ├── DayAgenda.qml          # Agenda del día en la banda (+ papelera, deshacer)
│   │   ├── EventEditor.qml        # Formulario de evento, sobre la misma banda
│   │   │
│   │   │  # ── Indicadores ──
│   │   ├── BatteryArc.qml         # Arco de batería (Canvas, por debajo del 20 % avisa)
│   │   ├── MediaArc.qml           # Arco de progreso del reproductor
│   │   ├── LevelBar.qml           # Barra de nivel con arrastre y clic al punto
│   │   ├── LevelSlider.qml        # El mismo control, en versión grande/vertical
│   │   ├── NetIcon.qml            # Wi‑fi por nº de arcos / Ethernet / desconectado
│   │   ├── BluetoothGlyph.qml     # Glifo de BT (símbolo de RF)
│   │   │
│   │   │  # ── Botones y controles reutilizables ──
│   │   ├── CircleButton.qml       # Botón circular con glifo
│   │   ├── IconButton.qml         # Botón cuadrado con glifo, área de 46×46
│   │   ├── TextButton.qml         # Botón con etiqueta
│   │   ├── PowerButton.qml        # Botón CUADRADO (chip, radio 12) sin etiqueta
│   │   ├── RoundToggle.qml        # Tile/fila de ajuste rápido (grid 2×2 y fila completa)
│   │   ├── ToggleSwitch.qml       # Interruptor on/off
│   │   ├── Chevron.qml            # La flecha › de carruseles y menús
│   │   ├── PanelHeader.qml        # Cabecera común de los paneles (volver + ✕)
│   │   ├── NetInfoRow.qml         # Fila de dato de las hojas de red (etiqueta / valor)
│   │   ├── NetLinkRow.qml         # Fila-píldora que salta a otra hoja (glifo + ›)
│   │   ├── NetField.qml           # Campo de texto con etiqueta (IP, puerta, DNS)
│   │   │
│   │   │  # ── Capturadores de clic (uno por pantalla, en shell.qml) ──
│   │   ├── PowerCatcher.qml       # Clics fuera de la shell cierran el menú
│   │   ├── PanelCatcher.qml       # Idem para el panel, la vista «hoy», los medios
│   │   │                          #   y los dos paneles del pill (temporizador
│   │   │                          #   y grabador: config o control)
│   │   └── moon-stars.svg         # El único asset gráfico del repo
│   └── widgets/
│       ├── Delayer.qml            # Retardo con NumberAnimation (sustituto de Timer)
│       └── WheelGesture.qml       # La rueda cuenta gestos, no eventos (touchpad)
├── services/                      # 29 singletons compartidos (módulo qs.services)
│   ├── Settings.qml               # Configuración (lee/guarda settings.json).
│   │                              #   Aquí NO viven los colores ni las fuentes:
│   │                              #   eso es Theme, que es lo que no se cambia
│   ├── Theme.qml                  # Fichas de diseño: lo que NO es configurable
│   │                              #   (rojo de peligro, rojo de grabación, las
│   │                              #   dos fuentes de iconos y la silueta)
│   ├── Surfaces.qml               # Qué superficies hay abiertas y a quién cierran
│   ├── Time.qml                   # Hora del sistema formateada
│   ├── Audio.qml                  # Volumen/mute vía pactl/wpctl (eventos) + OSD.
│   │                              #   El anti-duplicado de pulsaciones es StepGuard
│   ├── Brightness.qml             # Brillo vía sysfs + udev (eventos) + OSD.
│   │                              #   El anti-duplicado de pulsaciones es StepGuard
│   ├── Battery.qml                # Batería + carga (udev, red de seguridad 5 min)
│   ├── Network.qml                # Wi‑fi/red vía nmcli: estado, bandas, clave WPA
│   │                              #   + el túnel VPN (misma salida `dev status`)
│   │                              #   + los perfiles VPN guardados (a demanda)
│   │                              #   + la conexión ACTIVA y su IPv4 (IP estática/DHCP)
│   ├── Vpn.qml                    # VPN: servidor/protocolo/carga y las acciones
│   │                              #   (protonvpn-cli y `nmcli con up` de perfiles).
│   │                              #   El «hay túnel» es de Network
│   ├── BtState.qml                # Estado y encendido del Bluetooth (persistente)
│   ├── BtWatch.qml                # Cuidador del Poly Voyager (escaneo y vinculación)
│   ├── PowerProfile.qml           # Perfil de energía (power-profiles-daemon)
│   ├── NightLight.qml             # Filtro nocturno: preajustes + scripts/bluenight
│   ├── Monitors.qml               # Monitores y su escala (Freelunch)
│   ├── Fullscreen.qml             # ¿Hay ventana a pantalla completa? (niri)
│   ├── Workspaces.qml             # Espacios de trabajo de niri (workspaces+windows
│   │                              #   por IPC, event-stream como Fullscreen), para
│   │                              #   el aviso transitorio dentro del pill
│   ├── Glyphs.qml                 # Diccionario de glifos: el carácter exacto de
│   │                              #   cada icono, escrito una sola vez
│   ├── Notifications.qml          # Daemon D-Bus + banner en el island
│   ├── Screenshot.qml             # Menú de captura + overlay de región/ventana
│   ├── StepGuard.qml              # Filtro de pulsaciones repetidas (volumen y
│   │                              #   brillo), con un reloj independiente por tecla
│   ├── Panel.qml                  # Estado del panel de ajustes (vista y altura)
│   ├── Power.qml                  # Menú de energía (abre/cierra/ejecuta acciones)
│   ├── Wallpapers.qml             # Selector de fondos (lista + swaybg)
│   ├── Today.qml                  # Vista «hoy»: día elegido, gestor/vistazo y
│   │                              #   el alto de la cápsula (fuente única)
│   ├── Events.qml                 # Agenda local: lee events.json una vez y lo
│   │                              #   maneja entero en memoria, con deshacer
│   ├── Faces.qml                  # Qué cara enseña el pill: hora, grabación o
│   │                              #   temporizador, y quién la elige (la rueda)
│   ├── Chrono.qml                 # Temporizador/cronómetro: plazo (nunca acumula),
│   │                              #   cuenta atrás con duración o cronómetro que
│   │                              #   cuenta hacia un objetivo, superficies
│   ├── Media.qml                  # Medios MPRIS con el servicio nativo + burbuja
│   ├── Record.qml                 # Grabador: wf-recorder (h264 VAAPI, sin CPU) y,
│   │                              #   al grabar una VENTANA, niri-window-rec (niri
│   │                              #   sigue a la ventana), ffmpeg aparte para el
│   │                              #   micrófono, señales para parar/pausar, pegado
│   │                              #   de los trozos, reloj y superficies
│   └── Launcher.qml               # Lanzador: lista de apps, teclado exclusive, abrir
├── scripts/
│   ├── Makefile                   # Compila bluenight y niri-window-rec
│   ├── powerprofile.sh            # Perfil de energía por D-Bus (busctl), no powerprofilesctl
│   ├── bluenight.sh               # Envoltorio que mantiene vivo el daemon de bluenight
│   ├── bluenight.c                # El filtro nocturno en C (wlr-gamma-control)
│   ├── niri-window-rec.c          # Grabador de UNA ventana: screencast de niri por
│   │                              #   D-Bus + PipeWire, y ffmpeg al final
│   ├── gamma-control-protocol.c   # Generado por wayland-scanner (versionado)
│   ├── gamma-control-protocol.h   # Ídem
│   ├── wlr-gamma-control-unstable-v1.xml   # El protocolo, tal cual
│   ├── make-chime.py              # Genera sounds/chrono-done.wav (sin dependencias)
│   ├── screenshot-region.sh       # Captura de región (grim + banner; carpeta y
│   │                              #   copia al portapapeles configurables)
│   ├── screenshot-screen.sh       # Captura del monitor enfocado (ídem)
│   ├── screenshot-window-id.sh    # Captura de la ventana elegida con el picker
│   ├── quickshell-refresh-launcher # Llamado por el hook de pacman tras instalar
│   └── launcher-refresh.hook      # El hook en sí, para instalar en /etc/pacman.d/hooks
├── sounds/
│   └── chrono-done.wav            # Aviso de fin del temporizador (generado, 39 kB)
├── util/
│   ├── Base64.js                  # Solo codificador (encode). Ver nota de abajo
│   └── Dates.js                   # Fechas locales en JS puro, para que dos
│                                  #   servicios puedan usarlas sin ciclarse
└── config/
    ├── settings.json               # Ajustes de ESTA máquina. NO se versiona:
    │                               #   se reescribe entero en cada cambio, así
    │                               #   que en git solo daría conflictos. La
    │                               #   shell arranca sin él (defaults).
    └── settings.example.json       # Plantilla con los valores de partida
```

**El `.editorconfig` no está dentro de `shell/`.** Vive un nivel arriba, en
`~/.config/quickshell/.editorconfig`, a propósito: los `editorconfig` se heredan
hacia abajo, y así la misma regla (sangría de 2 espacios en QML/JS, LF, salto de
línea final) vale también para el panel.

**`util/Base64.js` solo codifica.** No tiene `decode`, y no es un descuido: para
escapar las comillas de un JSON al pasarlo a la shell basta con codificar, y la
decodificación la hace el binario `coreutils/base64` (por eso es dependencia, ver
abajo). El encoder sí es UTF-8 de verdad, con el caso de los pares surrogados
(emoji) bien, que es lo que rompía las rutas con acento como `Vídeos`.

**`scripts/powerprofile.sh` no usa `powerprofilesctl`**: va a D-Bus con `busctl`
porque en esta máquina el cliente viene sin el módulo `gi.repository` de Python
y no arranca. Si algún día se arregla, el shim se puede borrar y llamar al
cliente directamente.

**Los singletons de `services/` usan `import Quickshell` y no `import QtQuick`
para el `Singleton`**: el tipo viene del módulo de Quickshell. Sin él, el error
es `Type X unavailable ... Singleton is not a type`, que no apunta al import. Se
resuelven por directorio (`qs.services` → `./services`), no por `qmldir`, y eso
hace que `qmllint` dé `unqualified`/`missing-property` en cada referencia a
otro singleton: es ruido esperado, no un fallo. La única excepción es
`Theme.qml`, que importa `QtQuick` **además** para poder llamar a `Qt.alpha` en
`Theme.silhouette()`; el `Singleton` le viene igual de Quickshell.

**`services/Surfaces.qml` es la tabla única de las superficies.** El island se
MUEVE (morph) según cuál esté puesta, así que solo puede haber una: si dos
quedan a la vez, la lista de `states` de `Island.qml` se queda sin ningún `when`
que cuadre y la píldora conserva las medidas del morph anterior con los
contenidos de las dos dentro. Antes cada `open()` de cada servicio repetía su
propia lista de «lo que hay que cerrar» y por eso se colaban (`Media.open()` no
cerraba la burbuja, `Chrono.openOptions()` no cerraba los menús…). Ahora abrir
algo es `Surfaces.open("nombre")` y no se puede olvidar de nadie.
`Surfaces.active` es **derivada**, no un estado guardado: no puede desincronizarse.

**Las banderas de superficie de `Island.qml` se leen de `Surfaces.active`
DIRECTAMENTE, sin pasar por `root.surface`.** Esto parece un detalle de estilo y
es el bug que dejaba el lanzador en negro.

El island decide qué estado está puesto con los `when` de su lista de estados:
`pill` es `!root.osd && !root.notif && !root.morphs` y `launcher` es
`root.launcher && !root.osd && !root.notif`. Si las banderas cuelgan de
`root.surface` (que a su vez es `Surfaces.active`), la propagación de bindings va
en **dos fases**: primero `root.morphs`, después `root.surface` → `root.launcher`.
En el hueco, `morphs` ya vale `true` —así que el `when` de `pill` es falso— pero
`root.launcher` todavía vale `false` —así que el `when` de `launcher` también—:
**no hay ningún estado activo**. El motor entra en el estado vacío `""`, y cuando
`launcher` llega a `true` la transición que corresponde sería `""→launcher`, que no
está en la lista: la de `pill→launcher` no llega a buscarse.

Lo que se veía era esto: el island saltaba de 150×36 a 760×560 **de golpe** (los
`PropertyChanges` del estado sí se aplican aunque la transición no corra) y el
contenido se quedaba en `opacity: 0` para siempre, porque el `PropertyAction` que
enciende `panelOpen` vive *dentro* de la transición. El launcher se veía como un
**rectángulo negro**: la animación de cuatro actos (partirse, bajar, reunirse,
expandirse) no se ejecutaba nunca.

Por eso las seis banderas (`power`, `wallpaper`, `launcher`, `today`, `timer`,
`record`) y también `Surfaces.morphs` están escritas con las banderas de los
servicios directamente, sin ninguna propiedad intermedia. Todas cambian en la
misma fase y el hueco no existe. `root.surface` se sigue declarando —la usan
`visible` y `onLauncherChanged`— pero ya no es el padre de nada.

**El `when` de `pill` tampoco usa `!root.morphs`: usa las seis banderas una a
una.** `morphs` llega de `Surfaces.morphs`, que es una propiedad DISTINTA de
`Surfaces.active` y por tanto se notifica en otra fase. Con `!root.morphs` al
abrir pasaba lo contrario que al cerrar: al abrir, `launcher` se ponía `true`
mientras `morphs` seguía `false`, y los dos `when` quedaban ciertos a la vez (lo
que el motor tolera, porque `pill` va el primero en la lista); al cerrar, `launcher`
se ponía `false` con `morphs` todavía `true` y **los dos quedaban falsos**, que es
el caso que no tolera. Resultado: al cerrar, ningún estado activo → el motor a
`""` → la transición `launcher→pill` no se buscaba → el panel saltaba a 36 px de
golpe y `descend` se quedaba en `true`, con la isla pegada abajo. Con las seis
banderas, todas leen de `Surfaces.active` y se notifican juntas: siempre hay
exactamente un estado, en los dos sentidos.

**El cierre no puede tocar a mano lo que la transición anima.** En
`onLauncherChanged` había `root.splitOffset = 0`, `root.splitOpacity = 0` y
`capsule.opacity = 1`. Esas son exactamente las tres propiedades que la transición
de cierre anima, y en QML una asignación por JavaScript a una propiedad que una
animación tiene entre manos **le roba el control**: la animación se queda fija y
muere en el primer fotograma. Por eso el cierre se veía como un salto. Ahora el
handler solo se ocupa de `descend` en el caso de relevo, y cada transición de
salida de `launcher` deja las tres donde tiene que acabar.

**El cierre es la imagen espejar de la apertura**, con los mismos tiempos: panel
36→560→36 en 320 ms, `splitOffset` 0→1→0, y la `PropertyAction` de `descend` a
la mitad de la separación (130 ms de 260) para que la ventana suba pegada a las
mitades en vez de subir sola. Antes la de `descend` iba al principio del bloque, y
como ese bloque arrancaba en 0 ms, la ventana empezaba a subir con las mitades
todavía juntas (`splitOffset` 0) y a media contracción (`h=141`): se veía la
píldora subir sola y, 200 ms después, las mitades separarse ya arriba.

Cómo se encontró: el banco mete un `PropertyAction` con un marcador al principio de
cada una de las 72 transiciones, y al abrir el launcher no salía ninguno, mientras
que al cerrarlo salían `launcher->pill` y `pill->osd`. O sea: solo fallaban las
transiciones **hacia** una superficie. Un banco mínimo con la misma lista de 9
estados y la transición copiada literal **sí** funcionaba, lo que deja el problema
fuera de la transición y de los estados.

**El Bluetooth no tiene script: son dos servicios.** `services/BtState.qml`
aplica al adaptador el estado guardado (`Settings.btPower`) y, con el radio
encendido, lo deja *pairable* y *discoverable* con timeout 0 para que el móvil
siempre encuentre el PC como "WolfArch". `services/BtWatch.qml` es el cuidador
del Poly Voyager Legend 50: escanea en ventanas cortas (`discovering`), y si lo
ve sin vincular lo empareja (`pair()`), le hace *trust* + *connect*, y si dos
emparejamientos seguidos no cuajan borra el objeto (`forget()`) y reintenta
limpio. Antes eran `scripts/bt-bluez-init.sh` y `scripts/bt-poly-watcher.sh`, un
bucle bash con un `bluetoothctl` por vuelta, un pidfile para no duplicarse y un
log aparte en `/tmp`; ahora el ciclo es el propio Singleton (que por definición
no se instancia dos veces) y el rastro va al log de la shell. Ninguno de los
dos toca nada con el BT apagado a propósito, que es lo que respectaba el script.

`quickshell-refresh-launcher` está además instalado en `/usr/local/bin`, y de ahí
lo invoca el hook de pacman `launcher-refresh.hook` después de cada instalación:
la copia **que se ejecuta es la de `/usr/local/bin`**, no la del repo. Editar la
del repo no cambia nada hasta que se reinstale:

```sh
sudo install -m 755 scripts/quickshell-refresh-launcher /usr/local/bin/
```

## Ejecutar

En desarrollo (el código vive en `~/.config/quickshell/shell`, dentro del repo de
dotfiles, que es `~/.config`):

```sh
quickshell -p ~/.config/quickshell/shell
```

Como config nombrada (para usarla con `qs -c shell` y el IPC) ya está en su
sitio, así que basta con:

```sh
quickshell -c shell
```

## IPC

```sh
# Acciones (las usan las teclas multimedia / de brillo / menú de energía de niri)
qs -c shell ipc call shell volume up | down | mute
qs -c shell ipc call shell brightness up | down
qs -c shell ipc call shell power toggle | open | close    # menú de energía
qs -c shell ipc call shell lock lock | unlock | toggle | state   # pantalla de bloqueo de la shell (el pill se transforma en la caja central)
qs -c shell ipc call shell wallpaper toggle | open | close  # selector de fondos
qs -c shell ipc call shell night toggle | cycle             # filtro nocturno: apagar/encender, o siguiente preajuste
qs -c shell ipc call shell powerprofile prev | next         # perfil de energía: ahorro ⇄ normal ⇄ turbo
qs -c shell ipc call shell powerprofileSet power-saver | balanced | performance   # fijo, por nombre
qs -c shell ipc call shell btpower on | off | toggle         # encendido del BT, con el estado GUARDADO (Settings.btPower)
qs -c shell ipc call shell btstatus                         # depuración: adaptador, enabled, discovering y dispositivos
qs -c shell ipc call shell vpn on | off | toggle | state      # VPN: conectar/cortar (ver «VPN»); "state" no toca nada
qs -c shell ipc call shell vpn list                                       # relee los perfiles VPN guardados
qs -c shell ipc call shell vpn use  <perfil>                              # levanta un perfil VPN
qs -c shell ipc call shell vpn drop <perfil>                              # lo baja
qs -c shell ipc call shell launcher toggle | open | close | refresh   # lanzador de apps
qs -c shell ipc call shell panel toggle | open | close   # panel de ajustes (burbuja expandida)
qs -c shell ipc call shell panelview toggles | wifi | bluetooth | power | brillo | sonido | night | vpn | wired | red   # abrir el panel YA en esa vista
qs -c shell ipc call shell media toggle | open | close     # burbuja de medios (MPRIS)
qs -c shell ipc call shell media playPause | next | previous | stop  # controles del reproductor
qs -c shell ipc call shell screenshot toggle | menu | open | close   # captura de pantalla con menú
qs -c shell ipc call shell screenshot capture              # captura directa en modo "rect"
qs -c shell ipc call shell screenshotCapture screen | rect | window   # captura directa con la forma elegida de una vez
#   OJO: con "rect" y "window" NO se captura al instante: se abre el overlay para
#   arrastrar la región o elegir la ventana, y se captura al soltar.
qs -c shell ipc call shell today toggle | open | close   # vista "hoy" (clic en el pill: carrusel de fechas + agenda + notificaciones)
qs -c shell ipc call shell cal toggle|next|prev|today|new|agenda|preview|close   # día, gestor y vistazo (ver «Vista «hoy»»)
qs -c shell ipc call shell timer toggle | open | close   # config en el pill (Mod+Shift+T)
qs -c shell ipc call shell timer options | close         # control en el pill (con cuenta en marcha es lo que abre Mod+Shift+T)
qs -c shell ipc call shell timer quick                   # arrancar/pausar al instante (Mod+Ctrl+T)
qs -c shell ipc call shell timer start | pause | resume | reset | cancel | dismiss
qs -c shell ipc call shell timer sound                    # oír el aviso de fin sin esperar a que acabe una cuenta
qs -c shell ipc call shell timer parse                    # las formas que entiende el IPC (el panel usa tres cajas)
qs -c shell ipc call shell timer mode        # alterna cuenta atrás ⇄ cronómetro
qs -c shell ipc call shell timer 600         # duración (cuenta atrás) u objetivo (cronómetro), en SEGUNDOS
qs -c shell ipc call shell timer 3h          # lo mismo con unidades o dos puntos: 3h · 90m · 1:30 · 45s
qs -c shell ipc call shell timer state       # depuración: modo/duración/objetivo/estado/cuenta
qs -c shell ipc call shell face ciclo         # un paso por la línea hacia delante: grabación → temporizador → hora (lo normal es la rueda)
qs -c shell ipc call shell face atras         # el mismo paso hacia atrás (lo que hace la rueda hacia arriba)
qs -c shell ipc call shell face hora | rec | timer | auto   # fijar la cara (`hora` es lo que hace el clic del pill), o volver al modo automático
qs -c shell ipc call shell face state         # depuración: cara elegida/cara a la vista/relevo
qs -c shell ipc call shell rec toggle ""     # config en el pill (Mod+Shift+R) o, si ya graba, el control
qs -c shell ipc call shell rec open | options | close ""   # abrir/cerrar cada superficie por separado
qs -c shell ipc call shell rec start | select | stop | pause | resume | dismiss ""
qs -c shell ipc call shell rec quick ""      # grabar/parar al instante con la última configuración (Mod+Ctrl+R)
qs -c shell ipc call shell rec mode ""                     # alterna pantalla ⇄ región ⇄ ventana
qs -c shell ipc call shell rec mode window                 # o fijo: screen | region | window
qs -c shell ipc call shell rec fps 60 | audio ""           # fotogramas (24/30/60) y audio del sistema ("1" | "0")
qs -c shell ipc call shell rec mic "" | mic 1 | mic 0     # el micrófono: alterna, o fijo
qs -c shell ipc call shell rec backend pulse|pipewire   # backend del audio (ver «Grabación»)
qs -c shell ipc call shell rec dir "~/Videos"               # carpeta de destino; "" = la de vídeo del sistema
qs -c shell ipc call shell rec state ""     # depuración: modo/fps/audio/mic/wf/menu/control/cara/estado/archivo
                                           #   (+ uniendo=1, trozos=N, micErr=… si está pegando o falló el micro)
# OJO: `rec` (como `cal`) pide SIEMPRE dos argumentos, y en las acciones sin
# argumento se pasa "" al final. Sin él, la llamada se rechaza.
qs -c shell ipc call shell cal select YYYY-MM-DD | day ±N | edit <id>
qs -c shell ipc call shell eventCreate '{"title":"Pan","date":"2026-09-26","start":"09:00","end":"10:00"}'
qs -c shell ipc call shell eventUpdate '{"id":1790386…,"title":"Pan XL","date":"2026-09-26","start":"09:00","end":"10:00"}'
qs -c shell ipc call shell eventDel <id> | eventUndo | eventRange YYYY-MM
#   Los cinco devuelven "ok" si se aceptó, o el motivo si no (título vacío, fecha
#   imposible, id que no existe, disco que no deja escribir). Antes devolvían
#   "ok" siempre, y desde el terminal no había forma de saber si se guardó.
#   eventRange devuelve el mes que ha quedado apuntado: "mes=2026-09".
qs -c shell ipc call shell eventState | todayState   # depuración: fase/mes/nº eventos/días/undo/error y estado de la vista
qs -c shell ipc call shell status        # vol/bri/OSD/chrono/rec actuales (osd: audio|brightness|notif|power|wallpaper|launcher|panel|media|today|timer|timeropts|record|recordopts|screenshot)

# Configurar sin interfaz
qs -c shell ipc call settings reload
qs -c shell ipc call settings setValue islandTopMargin 12
qs -c shell ipc call settings setValue clockFormat "HH:mm:ss"
qs -c shell ipc call settings getValue clockFormat
```

> Todo esto usa el **nombre** de la config (`-c shell`), que es como la arranca
> niri. La config está en `~/.config/quickshell/shell/`, que es el sitio donde
> Quickshell la busca, así que `-p` con una ruta solo hace falta si la mueves de
> ahí; entonces sería `qs -p <ruta> ipc call …`.

## Vista «hoy»

Abrir la vista «hoy»: clic en el pill central (con nada abierto) o
`qs -c shell ipc call shell today open`. Cierra con clic fuera, Escape o clic en
la banda del reloj. De arriba abajo:

- **Reloj fijo** (cabecera; clic en él = cerrar).
- **Carrusel de fechas**: rueda horizontal de días, con el día elegido en el
  cuadro central, la etiqueta de mes + año arriba y los días vecinos difuminados.
  Sin botones: la rueda del ratón y el arrastre recorren los días y al soltar se
  asientan en el más cercano. La rueda cuenta **dientes, no eventos**
  (`WheelGesture.pasos`): con el ratón una muesca es un día, y con el touchpad un
  movimiento de verdad —que avanza en proporción al dedo— en vez de treinta
  saltos. En horizontal el contenido va **con los dedos** (dedo a la izquierda →
  día siguiente, igual que al arrastrar con el ratón), y el eje se elige
  acumulado, de modo que un dedo en diagonal no se anula consigo mismo. Los días con eventos llevan **puntos** (hasta tres,
  con el color del primer evento del día), también en el cuadro central: el
  calendario se lee de un vistazo. El día elegido manda **en los dos sentidos**:
  si cambia desde fuera (flechas, salto de mes, IPC o el botón «+» tras crear) la
  rueda se va a él, y al soltar el arrastre es la rueda la que fija el día —con
  60 ms de retardo, para que recorrer días deprisa con la rueda del ratón no
  cambie el día elegido en cada paso—. Durante el arrastre no se sincroniza (una
  pausa a medio camino fijaría el día y la rueda daría un salto de vuelta).
- **El cuadro del día**: un solo rectángulo (68×66 cerrado) que con un clic NORMAL
  se transforma en la tarjeta del vistazo (380 de ancho) y del que salen los dos
  gestos. Relleno accent al 16 % con el borde en accent: el mismo color en los dos
  estados —el morph se ve por el contenido, no por un cambio de tono— y lo único
  que se anima de color es el borde, más presente con la tarjeta abierta (0.28
  cerrado, 0.42 abierto). Cerrado lleva el nombre del día en accent y la **cifra
  en foreground** (al revés era acento sobre acento dentro de un cuadro ya teñido,
  y la cifra central se leía más apagada que las laterales), con los puntos de los
  días con eventos del mismo tamaño y color que los de la rueda.
- **Vistazo del día** (clic NORMAL en el cuadro del día, o barra espaciadora):
  el cuadro crece hasta una tarjeta centrada y los días vecinos se apartan
  para dejarle sitio (se encogen y se difuminan según la distancia real que
  alcanzan, como en el carrusel de siempre). Es la agenda «de un vistazo»,
  **en su sitio** y de **solo lectura**: el listado vuelve a ser el del panel
  de antes, **una ficha por evento** —con su **raya de color** a la izquierda
  (el mismo color que su punto en el carrusel y que en el gestor), el **rango
  de horas** en columna fija de 78 y, a la derecha, el **título con el
  detalle** (lugar y notas) debajo—. La ficha **no se enciende al pasar el
  cursor ni lleva nada pulsable** —ni ✕, ni botones, ni papelera—: para tocar
  un evento hay que abrir el gestor. La cabecera va **alineada a los dos
  extremos** (el día a la izquierda con el nombre en accent y la cifra en
  foreground, el recuento a la derecha en muted) y un filete fino la separa de
  los eventos. Abajo, hasta **cinco eventos** de una vez (fichas de 34 con 2
  de hueco). En vez del «y N más», dos **galones** en la esquina inferior
  derecha que dicen si queda lista por ver: el de **abajo** mientras haya más
  por bajar (al empezar, que es cuando se ve) y el de **arriba** en cuanto la
  lista ha bajado; **cada uno desaparece al llegar a su extremo**, así que
  nunca hay un galón apuntando al vacío, y si todo cabe no se pinta ninguno.
  Se encienden y apagan con 130 ms de fundido y no son pulsables (el scroll es
  solo con la rueda). El galón se dibuja con dos trazos finos y puntas
  redondeadas (`components/island/Chevron.qml`, el de arriba es el mismo
  girado 180°) en vez de con un glifo, para no depender de la fuente; en un
  día sin eventos, un «Sin eventos este día» centrado en el cuerpo. Se recoge
  con **un clic en cualquier parte** —toda la tarjeta, incluido su aire de los
  lados, y el resto de la rueda—, también con Espacio o con Escape: no hay que
  acertar en el cuadro ni arrastrar hasta él. Con el vistazo abierto no hay
  más gestos que esos dos: **no se arrastra** ni la rueda de fechas ni el
  propio listado (la lista es un `ListView` no interactivo, sin Flickable que
  se quede con la pulsación) —el día se cambia con las flechas del teclado, o
  cerrando y arrastrando— y la rueda del carrusel está **congelada**: solo
  scrollea el listado de la tarjeta, tanto si el puntero está sobre ella como
  si está en los márgenes. El alto lo miden las mismas medidas que lo pintan
  (74 de estructura + 34 por ficha + 2 por hueco + 23 de la banda de los
  galones, con un suelo de 150): 275 con ocho eventos, 150 en un día vacío o
  de un solo evento. El de la cápsula con él, sin que el historial de
  notificaciones cambie de tamaño.
- **Banda del gestor** (clic DERECHO en el cuadro del día, `Enter` o el botón
  **+ Nuevo**): la agenda completa del día elegido, con la cabecera (día en accent
  y recuento) y hasta cinco filas de evento. Las filas son un **listado, no una
  pila de botones**: sin caja de fondo (solo aparece al pasar el cursor), con una
  raya de 2 px del color del evento, la hora en columna fija de 68, el título, la
  línea de detalle (lugar y notas) y un filete de 1 px que las separa. La
  **papelera solo aparece al pasar el cursor** por la fila —cuadro de 28 con el
  glifo a 16, que se pilla rápido y sin afinar—, y el difuminado del borde
  (parecía una sombra) ya no está: del "+N más" avisa ahora la banda de abajo,
  que lleva los mismos dos galones de la vista «hoy» (abajo mientras quede
  lista por bajar, arriba en cuanto ha bajado, cada uno desaparece en su
  extremo). Con más de cinco eventos la lista scrollea con la rueda. Clic en
  una fila = editarla; la papelera la borra, y el borrado sale con una barra
  de **Deshacer** (5 s) abajo. La papelera es un botón de verdad: su
  `TapHandler` va con `gesturePolicy: WithinBounds` para que coja la **presa
  exclusiva** al pulsar. Por defecto el handler solo coge la presa pasiva y no
  para la propagación, así que el clic le llegaba también al handler de la fila
  (que es su ancestro) y al borrar se abría además el formulario. Para crear un
  evento está su botón **+ Nuevo**,
  con el icono bien centrado (en esta fuente los glifos de Material llenan su
  caja de avance exacta, así que no lleva desplazamiento) (tampoco hay atajo
  en el clic derecho del cuadro). Vistazo y gestor son **excluyentes**: abrir
  uno recoge el otro, así que nunca hay dos agendas en pantalla.
- **Historial de notificaciones** con dos acciones en su cabecera:
  - **Silenciar**: las notificaciones dejan de hacer banner (el pill no hace
    morph); solo quedan en el historial. Alterna con otro clic y se persiste
    en `settings.json`.
  - **Borrar todo**: vacía el historial (atenuado si está vacío).
- **Deslizar para borrar**: arrastra una notificación hacia la izquierda y
  suéltala pasada la franja roja para eliminarla una a una.

### Formulario de evento

Ocupa **la misma banda del gestor** que la agenda (mismo alto, sin recolocar nada) y sirve
tanto para crear como para editar: título, todo el día, inicio y fin (con − / +
de 15 min, escribibles), lugar, notas y color. La fecha es la del día elegido en
el carrusel, que se muestra en la cabecera. Enter guarda, Escape cancela, y los
errores de validación (título vacío, fin no posterior al inicio) se leen en la
línea de estado. La hoja se cierra sola al terminar de guardar, y para eso lleva
su propia marca (`guardando`): el Timer que la cierra espera la fase `"done"`
del almacén, que es **global** y también queda en `"done"` tras un borrado o un
deshacer, así que sin la marca abrir la hoja con el almacén en `"done"` la
cerraba a los 60 ms y había que pinchar dos veces.

### Atajos de teclado (con la vista abierta)

| Tecla | Qué hace |
| --- | --- |
| `←` `→` | un día antes / después (mueve el carrusel) |
| `↑` `↓` | una semana antes / después |
| `Re Pág` `Av Pág` | mes anterior / siguiente |
| `Inicio` o `T` | volver a hoy |
| `Espacio` | abrir / recoger el vistazo del día |
| `Enter` o `N` | nuevo evento en el día elegido (abre el gestor con el formulario) |
| `Esc` | cerrar por capas: formulario → gestor → vistazo → vista |

### Agenda local

Los eventos viven en `~/.config/shell/events.json` y los gestiona
`services/Events.qml`: todo local, sin red, sin cuentas y sin OAuth. (Hubo un
`scripts/gcal.py` para Google Calendar; se borró por estar sin usar desde hace
años, y su `.pyc` también estaba en el índice.) Validación en el servicio: título
obligatorio, fechas `AAAA-MM-DD`, horas `HH:MM`, fin posterior al inicio salvo
eventos de todo el día, color de una paleta fija y topes de 120 caracteres en
título/lugar y 600 en notas. Escritura atómica (fichero temporal y `rename`, que
es lo que `FileView.atomicWrites` hace por debajo).

#### Sin script: el fichero entero vive en memoria

Antes esto era `scripts/events.py`, y el servicio lo llamaba como a cualquier
otro proceso: un `python3` por operación. Medido en esta máquina, **26 ms y un
proceso por llamada**, de los cuales 23,6 eran solo arrancar el intérprete. Y no
era una llamada por acción: guardar un evento disparaba además un `grid` para
recargar el mes, así que crear o borrar costaba **dos procesos y ~52 ms**, igual
que abrir el calendario o cambiar de mes.

Ahora el fichero se lee **una vez** (al primer uso del servicio) y se escribe en
cada cambio; todo lo demás son búsquedas en memoria. En la práctica no queda
ningún proceso en el camino de la agenda, y con él se fueron la cola de
peticiones, el watchdog de 45 s, el `SplitParser`, el `StdioCollector` y unas
150 líneas de python que nadie más usaba.

Lo que se ganó, más allá del tiempo:

- **La rejilla de 6×7 ya no cuesta 42 llamadas.** Antes `grid AAAA-MM` traía el
  rango entero en una llamada; ahora ni siquiera hace falta el rango, porque
  `eventsFor`/`countFor` leen de un índice fecha → eventos que hay en memoria.
  Un día de otro mes se encuentra sin recargar nada.
- **Memoria y disco no pueden divergir.** Se escribe primero y, solo si el
  fichero acepta la escritura, se publica en memoria. Si el disco no deja
  escribir, el evento no aparece en la rejilla ni se ofrece «deshacer» por un
  borrado que no ocurrió. Al revés —publicar y rezar— el evento se veía en el
  calendario y desaparecía al reiniciar, sin que nadie se enterase.
- **Ningún requisito de Python en tiempo de ejecución.** `python3` ya solo hace
  falta para generar el aviso sonoro, y eso se hace a mano, no al arrancar.

El **formato del fichero no ha cambiado ni un byte**, así que una agenda escrita
por la versión con python se lee igual. Se comprobó evento a evento contra el
script original —crear, editar, borrar, deshacer, y los rechazos de validación
con el mensaje exacto— con 0 diferencias, y con diez ficheros de entrada
diferentes: vacío, inexistente, heredado (sin `location`/`color`/`updated` y con
`desc` en vez de `notes`), id como texto, id no numérico, sin id, JSON que no es
una lista, JSON roto, arrays con basura mezclada, acentos y emoji, y el fichero
real de este equipo.

Dos cosas que conviene no deshacer al retocar esto:

- **Los ids son marcas de tiempo en milisegundos (13 dígitos) y NO pueden
  anotarse como `int`.** El `int` de QML son 32 bits con signo, así que
  `Date.now()` anotado como tal sale negativo y la búsqueda por id deja de
  encontrar nada. En Python un `int` no tenía ese límite, así que el bug no
  existía allí: salió al portar. Está avisado en `_newId` y en `_int`.
- **La ruta es `$HOME + "/.config/shell/events.json"`, escrita a mano** y no con
  `Quickshell.configPath()`, que depende de cómo arrancó la shell: si un día la
  configuración viviera en otro sitio, el usuario se encontraría la agenda vacía
  sin explicación. (`Quickshell.env` devuelve la cadena `"null"`, no vacío, si la
  variable no existe; de eso se encarga el respaldo.)

La capa QML es `services/Events.qml`: lee el fichero una vez y de ahí salen la
agenda, los puntos del carrusel y las validaciones del formulario por
`countFor`/`eventsFor`/`eventById`. El borrado guarda el evento quitado 5 s para
el «Deshacer», y el «Deshacer» solo se ofrece si el borrado llegó a guardarse.

## niri

En `~/.config/niri/conf.d/startup.kdl`:

```kdl
spawn-at-startup "qs" "-c" "shell"
```

Las teclas de volumen y brillo llaman a la shell (para disparar el OSD al
instante). En `~/.config/niri/conf.d/keybinds.kdl`:

```kdl
XF86AudioRaiseVolume allow-when-locked=true { spawn "qs" "-c" "shell" "ipc" "call" "shell" "volume" "up"; }
XF86AudioLowerVolume allow-when-locked=true { spawn "qs" "-c" "shell" "ipc" "call" "shell" "volume" "down"; }
XF86AudioMute        allow-when-locked=true { spawn "qs" "-c" "shell" "ipc" "call" "shell" "volume" "mute"; }
XF86MonBrightnessUp   allow-when-locked=true { spawn "qs" "-c" "shell" "ipc" "call" "shell" "brightness" "up"; }
XF86MonBrightnessDown allow-when-locked=true { spawn "qs" "-c" "shell" "ipc" "call" "shell" "brightness" "down"; }

# Menú de energía (Apagar/Reiniciar/Suspender/Bloquear)
Mod+Shift+Q hotkey-overlay-title="Power menu: apagar/reiniciar/suspender" { spawn "qs" "-c" "shell" "ipc" "call" "shell" "power" "toggle"; }

# Selector de fondos (miniaturas en el pill)
Mod+Shift+W hotkey-overlay-title="Wallpapers: selector de fondos" { spawn "qs" "-c" "shell" "ipc" "call" "shell" "wallpaper" "toggle"; }

# Lanzador de aplicaciones (el pill se divide y baja al centro de la pantalla)
Mod+Space hotkey-overlay-title="Launcher: aplicaciones" { spawn "qs" "-c" "shell" "ipc" "call" "shell" "launcher" "toggle"; }

# Panel de ajustes rápidos (la burbuja de estado expandida: wi‑fi, bt, brillo,
# volumen, VPN). También se abre con un clic en la burbuja; no tiene auto-cierre:
# se cierra con clic fuera, Escape, el ✕ o pulsando de nuevo Mod+P.
Mod+P hotkey-overlay-title="Ajustes rápidos: panel de la shell" { spawn "qs" "-c" "shell" "ipc" "call" "shell" "panel" "toggle"; }

# Temporizador / cronómetro: abrir la config en el pill, o arrancar/pausar al
# instante con la última configuración (ver «Temporizador»).
Mod+Shift+T hotkey-overlay-title="Temporizador: configurar (cuenta atrás / cronómetro)" { spawn "qs" "-c" "shell" "ipc" "call" "shell" "timer" "toggle"; }
Mod+Ctrl+T  hotkey-overlay-title="Temporizador: arrancar/pausar al instante" { spawn "qs" "-c" "shell" "ipc" "call" "shell" "timer" "quick"; }

# Grabador de pantalla: el menú de configuración en el pill, o grabar/parar al
# instante con la última configuración (ver «Grabación de pantalla»).
# OJO: los dos argumentos, con el "" final en las acciones que no lo usan.
Mod+Shift+R hotkey-overlay-title="Grabador: menú o, grabando, control" { spawn "qs" "-c" "shell" "ipc" "call" "shell" "rec" "toggle" ""; }
Mod+Ctrl+R  hotkey-overlay-title="Grabador: grabar/parar al instante" { spawn "qs" "-c" "shell" "ipc" "call" "shell" "rec" "quick" ""; }
```

> `Mod+Shift+R` y `Mod+Ctrl+R` en `conf.d/keybinds.kdl` dejan atrás los presets
> de niri `switch-preset-column-width-back` y `reset-window-height` (niri no
> admite dos acciones en la misma tecla, así que no cabían las dos cosas). Del
> preset de columna sigue estando `Mod+R`, que es la misma acción; y el otro
> preset de altura, `Mod+Ctrl+Shift+R`, no se ha tocado.

## Espacios de trabajo (aviso dentro del pill)

El indicador de espacios de niri **no es una burbuja**: vive **dentro del pill**
y es **transitorio** —aparece al cambiar de workspace **o de ventana
seleccionada**, enseña qué hay en cada espacio y se retira solo, como el OSD—.
Mientras está puesto el pill **no cambia de alto**: cada círculo mide 20 px como
el del pill y el anillo que lo rodea 2 más por lado (24 en total), de sobra
dentro del alto de reposo, así que el aviso solo cambia lo que enseña (y, como
mucho, el ancho, si hay muchos espacios). Muestra:

- **Una hilera de círculos de app, uno por espacio** —el mismo lenguaje visual
  de las burbujas del pill—. Cada círculo es el icono de la app **enfocada** en
  ese espacio (del tema del sistema, con `Quickshell.iconPath`) y **su anillo
  cuenta las ventanas repartiéndose**: tantos arcos iguales como ventanas tenga
  el espacio, todos partiendo la vuelta entera y con un hueco entre uno y el
  siguiente. Una ventana llena el anillo casi entero (queda la muesca de las
  12); dos, dos mitades enfrentadas; tres, tres tercios; cuatro, los cuatro
  cuartos de antes; y así hasta ocho, tope en el que el anillo se queda («lleno
  de líneas», toda la precisión que saca un vistazo). El contador no cambia de
  forma para *crecer en ancho*, que es lo que lo hacía inservible: el reparto va
  sobre la vuelta entera, así que todas las celdas miden lo mismo y la hilera
  queda alineada (una fila de puntos que crecía y encogía se leía, a este
  tamaño, como manchas sueltas). El contador va **en el anillo y no debajo del
  círculo** justo para no sumar alto: enrollado en el aro no añade nada —el
  anillo se pinta pegado por fuera del borde, sobre el fondo oscuro del pill,
  donde el trazo tiene contraste sin comerse el relleno del círculo—. Sin texto:
  ni título ni índice repetidos; el icono dice qué y el anillo dice dónde y
  cuánto, y una cabecera con icono + título solo habría duplicado lo que un
  círculo ya anuncia.
- El espacio **activo** lleva el círculo teñido de accent con el anillo en
  accent; el **urgente**, anillo rojo de aviso; el **vacío**, anillo tenue con un
  punto (existe, pero no hay nada que tocar ahí). Un **clic en un círculo** lleva
  a ese espacio (`niri msg action focus-workspace`): el aviso es un mando, y al
  aterrizar el propio niri relanza el aviso con el nuevo estado.
- Un **«ping» de escala en el círculo del espacio activo** en cada flash: si el
  disparo fue un Alt+Tab entre dos ventanas de la MISMA app, los iconos no
  cambian y el ping dice «tu selección se movió en ESTE espacio», sin depender
  de que algo cambie de dibujo.

Se enciende o apaga con `islandWorkspaces` (`always` de serie —avisa en cada
cambio—, `auto` solo con más de un espacio, `off` nunca). No tiene el modo
«Con el ratón» de las burbujas: un indicador de dónde estás se mira sin querer,
no se consulta a propósito. Cuánto se queda puesto lo decide
`islandWorkspacesDuration` (1600 ms de serie): el reloj del aviso, como el del
OSD.

### Cómo se lee niri

Esta build de Quickshell (0.3.2) **no trae `Quickshell.Services.Niri`** —entre los
compositores solo están Hyprland e I3—, así que los espacios se leen por el IPC de
niri, con el mismo patrón que `Fullscreen.qml`: un `niri msg --json event-stream`
de larga vida que avisa, y una consulta que se repregunta solo entonces, con las
DOS mitades en una orden y un marcador de línea —`workspaces` y `windows`—,
porque el aviso enseña QUÉ hay en cada espacio y necesita las dos (más una red
de seguridad de 5 s que además revive el stream si muere). `services/Workspaces.qml`
es el singleton: publica la lista ENTERA en cada cambio —nunca la muta, que un
`var` mutado no notifica— y solo cuando la firma cambia, para que la red de
seguridad no despierte a los bindings cada 5 s.

Los espacios son **por encargo**: niri los crea y los destruye según hagan falta,
así que la lista cambia sola y el aviso la LEE, no la supone. Cada pantalla
enseña los suyos (`Workspaces.forOutput`): el island es una ventana por pantalla.
El disparo es un cambio en la **firma** `índice:ventana seleccionada` del espacio
activo de esa pantalla —no un evento crudo: `WorkspaceActivated` no dice en qué
output aterrizó, y derivarlo del cambio de la lista evita adivinar y evita
parpadear al arrancar (la primera lectura no avisa)—. La firma lleva la ventana
seleccionada dentro: Alt+Tab (o abrir una app, o cerrar la seleccionada) cambia
«lo que toca ahora» aunque no cambies de espacio, y eso también es un aviso con
algo que enseñar. La firma la calcula el servicio leyendo su `_sig`, que incluye
la ventana seleccionada de cada espacio para que el cambio de selección REPUBLIQUE
aunque el título no cambie.

> ¿Por qué dentro del pill y no una burbuja? La burbuja era una tercera pieza de
> la fila que había que colocar, recolocar al crecer y ceder sitio; el aviso
> dentro del pill usa el mecanismo del OSD que ya existe (cambiar un momento el
> contenido y volver a la misma cara), no añade territorio a la fila —ni la
> recoloca: el alto ni se toca— y de paso enseña el contenido de cada espacio,
> cosa que un punto no puede decir.

## Configuración

Todo se guarda en `config/settings.json` (editable a mano; la shell lo vigila
y se actualiza al vuelo).

| Opción                  | Descripción                                                   |
| ----------------------- | ------------------------------------------------------------- |
| `clockFormat`           | Formato de hora del pill: `hh:mm`, `hh:mm AP`…                |
| `background`            | Fondo del pill (`#AARRGGBB` soportado). Negro puro por defecto. |
| `foreground`            | Color del texto.                                              |
| `accent`                | Color del acento (barra e icono del OSD).          |
| `muted`                 | Texto secundario.                                             |
| `islandPositionX`       | Posición horizontal del pill (0-100, % de ancho).             |
| `islandTopMargin`       | Separación del borde superior (px).                           |
| `islandBottomMargin`    | Banda reservada debajo del pill (px).                         |
| `islandCollapsedWidth`  | Ancho del pill (px).                                          |
| `islandCollapsedHeight` | Alto del pill (px).                                           |
| `islandExpandedWidth`   | Ancho del OSD expandido (px).                                 |
| `islandExpandedHeight`  | Alto del OSD expandido (px).                                  |
| `islandRadius`          | Radio del pill (px).                                          |
| `islandShape`           | Forma del pill: `pill` (cápsula suelta con las cuatro        |
|                         | esquinas redondeadas, por defecto) o `notch` (pegada al borde |
|                         | superior, con forma de copa: los lados se abren hacia fuera   |
|                         | al subir —más ancho pegado al borde y estrechándose hacia     |
|                         | abajo— y las esquinas de abajo redondeadas; el margen         |
|                         | superior no se aplica).                                       |
| `islandWorkspaces`      | Aviso de espacios de niri dentro del pill (transitorio, al  |
|                         | cambiar de workspace): `always` (avisa en cada cambio, por  |
|                         | defecto), `auto` (solo con más de un espacio) u `off`       |
|                         | (nunca).                                                    |
| `islandWorkspacesDuration` | Cuánto se queda el aviso de espacios antes de volver a la cara (ms). 1600 por defecto. |
| `osdDuration`           | Tiempo que permanece el OSD antes de recogerse (ms).          |
| `osdMorphDuration`      | Duración del morph pill→OSD (ms).                             |
| `osdIconFont`           | Fuente de iconos del OSD. Por defecto `Symbols Nerd Font`.    |
| `osdIconSet`            | Estilo de glifos del icono: `md` (Material Design, los del    |
|                         | panel de ajustes, por defecto), `ph` (Phosphor, como Ambxst)  |
|                         | o `fa` (Font Awesome).                                        |
| `minBrightness`         | Brillo mínimo permitido (%) — 0 permite apagar la pantalla. |
| `notifyDuration`        | Duración del banner de notificación (ms) cuando la app no     |
|                         | indica expiración. Por defecto 5000.                          |
| `islandNotificationWidth`  | Ancho del pill expandido en modo notificación (px).        |
| `islandNotificationHeight` | Alto del pill expandido en modo notificación (px).         |
| `islandNotifRadius`     | Radio del banner de notificación (px): más generoso que el   |
|                         | pill para que no se vea cuadrado. 28 = redondeado, 32 =      |
|                         | píldora completa. Por defecto 28.                            |
| `islandPowerWidth`      | Ancho del island en modo menú de energía (px). 300.          |
| `islandPowerHeight`     | Alto del island en modo menú de energía (px). 64.            |
| `islandWallpaperWidth`  | Ancho del island en modo selector de fondos (px). 700.       |
| `islandWallpaperHeight` | Alto del island en modo selector de fondos (px). 350.        |
| `islandLauncherWidth`   | Ancho del island en modo lanzador (px). 760.                  |
| `islandLauncherHeight`  | Alto del island en modo lanzador (px). 560.                   |
| `islandTimerWidth`      | Ancho del island con un panel del temporizador (px). 320.      |
| `islandTimerHeight`     | Alto del island con ese panel (px). 172. La fila del medio     |
|                         | absorbe el sobrante, así que admite cualquier alto. Coincidía  |
|                         | con el grabador y ya no: son dos claves distintas, y el        |
|                         | grabador es el único que creció (ver `islandRecordWidth`).     |
| `timerLastSec`          | Duración y modo con los que arrancó la última vez (se         |
|                         | recuerdan entre sesiones; los usa `Mod+Ctrl+T`).             |
| `timerLastMode`         | `countdown` o `stopwatch`.                                     |
| `timerSecUntouched`     | `true` mientras nadie ha escrito una duración: la cuenta       |
|                         | atrás enseña y arranca el 1 h 45 de serie. No lo pinta de     |
|                         | gris (el gris es solo de las unidades de relleno). Se apaga     |
|                         | sola al primer preset, ±, caja o IPC que escriba un valor, y  |
|                         | solo entonces `timerLastSec` es la última cuenta. `true` por  |
|                         | defecto, así que el valor guardado (los 5 min de fábrica) no  |
|                         | se pierde: vuelve con su ficha.                                |
| `timerTargetSec`        | Objetivo del cronómetro, en segundos. `0` = sin objetivo:     |
|                         | cuenta arriba libre y sin aviso. Aparte de `timerLastSec` a   |
|                         | propósito: alternar de modo no pisa el valor del otro.        |
| `timerSound`            | Suena el aviso de fin del temporizador. `true` por defecto.    |
|                         | También se alterna con el interruptor de la config.          |
| `islandRecordWidth`     | Ancho del island con los dos paneles del grabador (px). 380.   |
| `islandRecordHeight`    | Alto del island con esos paneles (px). 230. Config y control   |
|                         | miden lo mismo a propósito: así el pill no cambia de tamaño    |
|                         | al pasar de uno a otro. Es el panel más ancho de la shell sin  |
|                         | ser una vista, y el único que tiene que **nombrar** sus        |
|                         | ajustes: los tres modos llevan el nombre dentro de su ficha y  |
|                         | los dos sonidos en su pastilla, y a 320 de ancho esos nombres  |
|                         | no caben sin apretar lo que de verdad se pulsa. De alto, el    |
|                         | que deja repartir el cuerpo entre el círculo y las fichas sin  |
|                         | dejar un agujero al final.                                    |
| `recordLastMode`        | `screen` (pantalla completa, la de serie), `region` o         |
|                         | `window`. Es lo que se abre en `Mod+Shift+R` y lo que usa    |
|                         | `Mod+Ctrl+R`.                                                 |
| `recordFps`             | Fotogramas de la grabación: 24, 30 o 60 (el panel solo        |
|                         | ofrece esos tres; por IPC acepta cualquier entero de 1 a      |
|                         | 240). Por defecto 60.                                         |
| `recordAudio`           | Grabar también el audio del sistema (el monitor del   |
|                         | altavoz, no el micrófono). `true` por defecto.        |
| `recordAudioBackend`    | Backend de captura del audio: `pulse` (de serie) o `pipewire`.  |
|                         | Solo esos dos, que son los que wf-recorder entiende: cualquier |
|                         | otro valor hace que se grabe **sin audio y sin avisar**. Aquí   |
|                         | el nativo de PipeWire no rellena ni un buffer y el vídeo sale   |
|                         | mudo, y como el fallo es mudo el de serie es el medido.         |
|                         | (Grabando una **ventana** este ajuste no entra: `niri-window-rec` |
|                         | captura el monitor del sink por Pulse, que es lo que ya hacía  |
|                         | `-a@DEFAULT_AUDIO_SINK@.monitor`.)                              |
| `recordMic`             | Grabar también el micrófono, además del audio del     |
|                         | sistema. `false` por defecto: el micro va en un       |
|                         | proceso aparte (ver «El micrófono va aparte») y es un |
|                         | temporal más que se borra al final, así que no se    |
|                         | activa solo.                                         |
| `recordDir`             | Carpeta de los vídeos. Vacío = la de vídeo del |
|                         | sistema (ver «Dónde caen los vídeos»).            |
| `screenshotDir`         | Carpeta de las capturas del menú (Mod+Shift+S).  |
|                         | Vacío = la de capturas del sistema (misma        |
|                         | resolución que `recordDir`, pero con             |
|                         | XDG_PICTURES_DIR y /Screenshots al final; ver    |
|                         | «Dónde caen las capturas»).                      |
| `screenshotClip`        | Copiar la captura al portapapeles además de      |
|                         | guardarla. `true` por defecto. Apagado = solo    |
|                         | archivo.                                         |
| `terminalCmd`           | Prefijo de terminal para abrir apps con `Terminal=true`       |
|                         | (p. ej. `"foot -e"`).                                         |
| `wallpaperDir`          | Carpeta con los fondos del selector. Vacío = estándar        |
|                         | (`~/Pictures/Wallpapers`).                                   |
| `powerOffCmd`           | Comando de "Apagar". `systemctl poweroff`.                   |
| `rebootCmd`             | Comando de "Reiniciar". `systemctl reboot`.                  |
| `suspendCmd`            | Comando de "Suspender". `systemctl suspend`.                 |
| `lockCmd`               | Comando de "Bloquear". Vacío (el default) usa la pantalla   |
|                         | de bloqueo DE LA SHELL (PAM, el pill que se transforma).   |
|                         | Cualquier comando aquí (`swaylock`, `hyprlock`…) sustituye  |
|                         | a la interna.                                              |
| `wallpaper`             | Fondo aplicado (ruta absoluta). Se guarda al elegir uno y se  |
|                         | reaplica al arrancar la shell. "" = ninguno. Es solo lo que  |
|                         | la shell recuerda: el punto de estado del selector lo marca  |
|                         | el `swaybg` que está vivo de verdad.                           |

## Dependencias

### En una máquina nueva

La shell no trae nada atado a un usuario concreto: las rutas del usuario salen de
`$HOME` y de las variables XDG, y los scripts de captura están **dentro** del repo
(`scripts/screenshot-*.sh`), referenciados con `Quickshell.shellPath`. Los únicos
ficheros que hay que crear a mano son dos, y ninguno es obligatorio.

```sh
# 1) Dependencias del sistema (Arch; el resto de distros es el equivalente).
sudo pacman -S --needed quickshell niri grim wl-clipboard waybar \
  wireplumber pipewire pipewire-pulse alacritty 2>/dev/null || \
sudo pacman -S --needed quickshell niri grim wl-clipboard \
  wireplumber pipewire pipewire-pulse

# 2) Fuentes de iconos. Sin Phosphor-Bold, el reproductor, el temporizador y el
#    OSD en set "ph" salen con cajitas vacías.
sudo pacman -S --needed ttf-nerd-fonts-symbols
# Phosphor-Bold no está en los repos: se copia el TTF a ~/.local/share/fonts.
install -Dm644 Phosphor-Bold.ttf ~/.local/share/fonts/Phosphor-Bold.ttf
fc-cache -f

# 3) Los binarios del repo (no se versionan; se compilan). Además de gcc/make y
#    wayland, para niri-window-rec hacen falta libpipewire, libdrm y glib2
#    (gio-2.0): sin ellos, grabar una VENTANA no funciona.
make -C scripts

# 4) Hook de pacman para que el lanzador se entere de apps nuevas (opcional).
sudo install -m 755 scripts/quickshell-refresh-launcher /usr/local/bin/quickshell-refresh-launcher
sudo install -m 644 scripts/launcher-refresh.hook /etc/pacman.d/hooks/

# 5) Ajustes: OPCIONAL. Sin esto la shell arranca igual con los defaults de
#    services/Settings.qml y crea el fichero en el primer cambio.
cp config/settings.example.json config/settings.json
```

**Dos cosas que la shell detecta sola y que conviene saber:**

- **La terminal** de las apps con `Terminal=true` se busca al arrancar entre
  `foot`, `alacritty`, `kitty`, `wezterm`, `gnome-terminal`, `konsole`,
  `xfce4-terminal` y `xterm`, y se usa la primera que exista. Si no hay ninguna, el
  lanzador lo dice en vez de perder la orden en silencio. Ponerla a mano en
  `terminalCmd` tiene prioridad sobre el sondeo.
- **La carpeta de fondos** es `~/Pictures/Wallpapers`, o la que se ponga en
  `wallpaperDir`. Con `wallpaper` vacío no se pone ningún fondo hasta que se elija
  uno desde el selector (Mod+Shift+W), que es lo normal en una máquina recién
  instalada.

`config/settings.json` **no se versiona** (ver `.gitignore`): es de cada máquina y
se reescribe entero en cada cambio, así que compartirlo en git solo da conflictos.

### La lista completa

- `wpctl` (paquete `wireplumber`) y `pactl` (paquete `pipewire-pulse`) para el
  volumen —se usan en lugar de `Quickshell.Services.Pipewire` (esta distro no
  expone los volúmenes del sink).
- `pw-play` (viene con `pipewire`) para el aviso de fin del temporizador.
- `udevadm` (del propio `systemd`) para los eventos de brillo.
- `Symbols Nerd Font` para los iconos del OSD y del panel de ajustes por
  defecto (Material Design `md`): viene con `nerd-fonts` en `/usr/share/fonts`.
- `Phosphor-Bold` (lo necesitan el OSD con el set `ph`, el reproductor y todo el
  temporizador, que lo pone a pelo: se instala copiando el TTF a
  `~/.local/share/fonts` y `fc-cache -f`.
  (Descargable de Phosphor; en el paquete `@phosphor-icons/web` va en
  `src/bold/Phosphor-Bold.ttf`).
- `ttf-nerd-fonts-symbols` para los sets `fa`/`md` del icono del OSD **y para
  los iconos del menú de energía** (glifos Font Awesome de power/reboot/moon/lock):
  ```sh
  sudo pacman -S --needed ttf-nerd-fonts-symbols && fc-cache -f
  ```
  Si algún día hay que cambiar de fuente, **no hace falta tocar ningún fichero de
  componentes**: el nombre está en `Theme.fontPhosphor`/`Theme.fontSymbols` y el
  carácter exacto de cada icono en `Glyphs`. Antes ambos estaban escritos a mano
  en 142 sitios, y un glifo cambiado a medias salía como un cuadrado vacío.
- `base64` (escritura de `settings.json`; viene con `coreutils`).
- ~~`python3` para `scripts/events.py`~~ → **ya no hace falta en tiempo de
  ejecución.** La agenda la lleva `services/Events.qml` entera en memoria y
  escribe el `events.json` con `FileView`, sin lanzar nada. Python solo queda
  para `scripts/make-chime.py`, que es una tarea de una vez: con el `.wav` ya
  generado, se puede desinstalar sin que la shell se entere.
- `ffmpeg` para el audio y el pegado de los trozos del grabador (proceso aparte,
  va con `wf-recorder` y con `niri-window-rec`, que codifica con el suyo).
- `libpipewire` + `libdrm` + `glib2` (`gio-2.0`), solo si vas a **grabar una
  ventana**: son las que necesita `scripts/niri-window-rec` para hablar con niri y
  consumir el nodo de PipeWire. Se compila con `make -C scripts`.
- `niri` (`niri msg`) para el overlay de captura de región y ventana, y
  `grim` + `wl-copy` para la captura de pantalla completa.
- `gtk-launch` (`gtk2` o `gtk3`, normalmente ya instalado) para abrir las apps
  `.desktop` del lanzador.
- `nmcli` (NetworkManager) para la red, el wi‑fi **y el túnel de la VPN**; `powerprofilesctl`
  (`power-profiles-daemon`) para los perfiles de energía.
- `protonvpn-cli` para el botón de VPN. Es opcional: sin él la fila se atenúa y
  la hoja dice el comando, y todo lo demás de la shell funciona igual.
  ```sh
  sudo pacman -S protonvpn-cli && protonvpn signin
  ```
  Ver «VPN» para por qué el botón solo conecta al servidor libre más rápido.
- `wf-recorder` para el grabador de pantalla (la shell degrada: si no está, el
  panel lo dice y da el comando). Necesita `libva` para el codificador por
  hardware; en Intel (la GPU que dibuja en niri) ya viene:
  ```sh
  sudo pacman -S wf-recorder
  ```
  Se usa en lugar de `ffmpeg -f x11grab` porque habla con el compositor por el
  protocolo de screencopy: los fotogramas llegan como buffers de GPU y los
  codifica la propia GPU, sin bajar nunca a CPU. Ver «Grabación de pantalla».

**Para recompilar los binarios del repo** (`bluenight` y, para grabar una ventana,
`niri-window-rec`), además:

- `base-devel` → `gcc` + `make`
- `wayland` → `wayland-scanner` y las cabeceras de `wayland-client`
- `libpipewire` + `libdrm` → el nodo de vídeo y los dma-buf, para `niri-window-rec`
- `glib2` → `gio-2.0`, que es el D-Bus con el que se le pide la ventana a niri

```sh
make -C scripts                  # compila bluenight y niri-window-rec
make -C scripts check-scanner    # avisa si tu wayland-scanner no es el de siempre
make -C scripts regen            # regenera el .c/.h del protocolo con el tuyo
```

Los ficheros `gamma-control-protocol.c` / `.h` **están versionados**, así que
`make` funciona sin `wayland-scanner`. Se versionan para poder compilar en una
máquina limpia; si tu `wayland-scanner` es de otra versión, `make regen` los
rehace y hay que commitear el par nuevo.

**Para que el brillo se pueda cambiar físicamente** (el OSD de brillo funciona
igual, pero sin esto el nivel no cambia):

```sh
sudo pacman -S brightnessctl
```

`brightnessctl` intenta escribir el sysfs y, si no puede, le pide el cambio a
`systemd-logind` por D-Bus (`Session.SetBrightness`), así que **no hace falta el
grupo `video`**. El grupo (más una regla udev) solo sirve para que el servicio
escriba el sysfs **directo**, sin el viaje por D-Bus:

```sh
sudo usermod -aG video $USER   # reinicia sesión para que aplique
```

**Portátil y sobremesa.** El servicio lee **todos** los dispositivos de
`/sys/class/backlight` y mueve **todos a la vez** con el mismo control (el slider
del panel y las teclas). El primero es la referencia de la que se lee el nivel.

- **Portátil:** suele haber uno —el panel interno (`intel_backlight`,
  `amdgpu_bl0`, `acpi_video0`…)— y funciona tal cual.
- **Sobremesa con monitores externos:** un monitor **no** expone
  `/sys/class/backlight`; su brillo va por **DDC/CI**. Para que aparezca como un
  backlight normal se carga `ddcci-driver-linux`, que crea un dispositivo por
  monitor (`ddcci1`, `ddcci2`…), y a partir de ahí la shell lo trata igual que el
  panel de un portátil:

  ```sh
  # Módulo (AUR; necesita base-devel/dkms)
  yay -S ddcci-driver-linux-dkms

  # Cargarlos al arrancar. `ddcci_backlight` crea los /sys/class/backlight/ddcciN
  # e `i2c-dev` da los /dev/i2c-* (el combo que funciona en Arch).
  printf 'i2c-dev\nddcci_backlight\n' | sudo tee /etc/modules-load.d/ddcci.conf
  ```

  El módulo va creando los `ddcciN` **unos segundos después** de arrancar (sondea
  el bus i2c), así que la shell no los ve en su primer sondeo: los watchers de
  udev la avisan cuando aparecen (evento `add`) y vuelve a sondear sola. Si aun
  así no sale ninguno, mira `dmesg`. Algunos monitores baratos necesitan más
  margen entre órdenes DDC, pero de eso se encarga el driver.

  El brillo es **global** (todos los monitores a la vez). En la hoja «Pantalla»
  ya hay un slider de brillo **por monitor**, pero hoy los tres mueven el mismo
  brillo (backend único). Para que sea por monitor de verdad hay que cablear cada
  slider a su dispositivo; el enlace
  `/sys/class/drm/cardN-<conector>/ddcci_backlight` que crea el driver es justo
  el mapa salida → dispositivo que hará falta.

**Sin ningún backlight** (sobremesa sin ddcci, o una máquina que no expone
ninguno) el slider de brillo no tiene nada que mover, así que su fila se oculta
del todo (ni slider muerto ni píldora). Un backlight real nunca tiene máximo 0,
así que 0 significa "no detectado". Y sin batería (sobremesa) el anillo del pill
se pinta completo con el **color de acento** del tema —no hay nivel que coloree,
así que no finge un verde de batería llena—.

## Particularidades de Quickshell 0.3.1 (Arch)

- **`Timer` no dispara como hijo directo del `PanelWindow`** (dentro de un
  componente sí, p. ej. dentro de `Island.qml`). El auto-cierre del OSD y del
  banner usa `Delayer` (NumberAnimation), sincronizado con la duración real de
  la animación.
- `FileView.text` es un **método** (`text()`), no una propiedad. Sí existe
  `FileView` en `Quickshell.Io` en esta versión: es lo que permite que
  `Settings.qml` se entere de una edición a mano de `settings.json` al vuelo
  (`watchChanges` + `onFileChanged`).
- **`FileView` también escribe**, y bien. `setText()`/`setData()` (heredadas de
  `FileViewInternal`) más `atomicWrites`, `blockWrites`, `loadFailed` y
  `saveFailed`. `Events.qml` guarda así la agenda entera, sin `Process` ni
  `mkdir -p` (`setText` crea el directorio padre si no existe). Tres cosas que
  salen de probarlo y no de leerlo:
  - `text()` **no vuelve a leer si solo cambia `path`**. Hay que pasar antes por
    `path = ""`, o devuelve el contenido viejo. Con `blockLoading: true` la
    lectura es síncrona, que es lo que permite mirar el disco de verdad desde
    un banco de pruebas.
  - Un `FileView` que apunta a un fichero inexistente **devuelve contenido
    viejo, no `""`**, y `loaded` no es de fiar de forma síncrona.
  - Con `blockWrites: true` la escritura es **síncrona** y `saveFailed` salta
    **dentro** de `setText()`, no después. Es lo que permite escribir primero y
    solo publicar en memoria si el disco ha aceptado (ver `Events._commit`), y
    también obliga a mirar una bandera, porque el `"done"` de después del
    `setText` pisaría al `"error"`.
- **`int` en QML son 32 bits con signo, no 64.** Cualquier marca de tiempo
  (`Date.now()`, 13 dígitos) anotada como `int` sale negativa. En JS sin
  anotar no pasa nada; el problema es solo la anotación. Rompió de forma
  silenciosa la búsqueda por id de la agenda al portarla de python, donde un
  `int` no tenía ese límite.
- `SplitParser` expone `onRead(data)`.
- `Process` tiene `environment` y `clearEnvironment`, y **`environment` extiende
  el entorno heredado**, no lo reemplaza. Eso es lo que permite pasar la clave
  del wi‑fi por el entorno en vez de por la línea de órdenes (ver `Network.qml`):
  `/proc/<pid>/cmdline` es world-readable y `/proc/<pid>/environ` es `0400`.
- No hay `const`/`let`/flechas dentro de funciones **tipadas** (`function f(x: int)`);
  fuera de ellas sí se usa arrow en los manejadores de señales. La regla la
  respeta todo el repo salvo `Faces.qml` y `Wallpapers.qml`, que la incumplen.
- No hay D-Bus expuesto a QML, así que `busctl` sigue siendo un proceso externo
  (lo usa `powerprofile.sh` y `bluenight.sh`).
- `Quickshell.execDetached` no devuelve código de salida: por eso `Settings.save()`
  no puede comprobar si su escritura funcionó. `Record.qml`, en cambio, sí
  comprueba el código de salida de sus procesos.

### Diseño: `Settings` y `Theme` son dos singletons a propósito

No es un capricho de organización: las dos cosas se portan de forma distinta y
mezclarlas las rompe.

- **`Settings`** es lo que el usuario **puede cambiar**. Se persiste en
  `config/settings.json`, y sus `default*` son el valor de partida de cada ajuste.
- **`Theme`** es lo que **significa algo**: el rojo de peligro, el rojo de
  grabación, las dos fuentes de iconos y la silueta. No es configurable porque no
  es un gusto, es un aviso.

La razón técnica de que no se mezclen es que un token de `Theme` que dependiera de
`Settings` (la silueta sí: sale del `foreground` del usuario) crearía un **ciclo de
singletons**, y los singletons no tienen orden de construcción. Por eso `Theme` es
de solo lectura, no depende de `Settings`, y la silueta es una **función** que
recibe el color en vez de un color fijo: `Theme.silhouette(Settings.foreground)`.

Antes los colores semánticos estaban en `Settings` y las fuentes también; estaban
porque era el único singleton "de valores" que había. Estaban mal: `Settings` es un
archivo de configuración y sus `default*` están para leerse de un vistazo, y si
ahí mingleasen colores y fuentes, buscar "el rojo" y buscar "lo configurable" serían
la misma búsqueda con dos respuestas distintas.

### `Glyphs`: el código numérico de cada icono, escrito una vez

Los glifos de la shell no son SVG: son caracteres de una fuente. El código numérico
estaba escrito a mano en **142 sitios** (ahora 99, y de esos 27 son la única copia:
la de `Glyphs`). El problema era que el mismo icono estaba declarado con **nombres
distintos en ficheros distintos** (`playGlyph` en tres paneles, `soundOn` y `phHigh`
para el mismo altavoz, `stopGlyph` y `closeGlyph` para la misma X). Cambiar un glifo
era buscar y rezar, y si un panel se quedaba atrás la shell mostraba dos iconos
distintos para la misma cosa **sin que nada lo delatara**.

`Glyphs` solo tiene lo que **más de un fichero** necesita; si un glifo lo usa un solo
componente, vive en ese componente. Y el código numérico no dice nada de qué fuente lo
dibuja: un glifo puesto en la fuente que no toca sale como un cuadrado vacío, así que
cada grupo de `Glyphs` dice su fuente y quien lo usa pone `font.family` en el `Text`.
Por eso `Theme` y `Glyphs` son dos singletons y no uno: la fuente y el glifo son dos
decisiones distintas.

### `StepGuard`: por qué un filtro de pulsaciones es un singleton

Algunos teclados y el compositor entregan la misma tecla dos veces por pulsación, y
sin filtro un solo dedo baja dos pasos de volumen. El filtro necesita **estado**
(cuándo fue el último paso y hacia dónde iba), y ese estado tiene que ser
**independiente por tecla**.

Antes `Audio.qml` y `Brightness.qml` tenían cada uno su copia del filtro, y se
referenciaban con un «ver `Brightness.qml`». No se podía extraer a un módulo `.js`
porque un `.js` con variables de nivel de módulo compartiría un único estado entre
todos los que lo importan, y entonces «subir el volumen» seguido de «subir el brillo»
dentro de 160 ms **se comería el segundo paso**: un bug invisible y difícil de
reproducir. Por eso el estado vive en un singleton, en un mapa indexado por clave.

El banco de equivalencia (`/tmp/opencode/stepguard.cjs`) extrae el cuerpo real de
`StepGuard.allow` del fichero y lo compara contra el algoritmo viejo en 500 000
llamadas: 0 diferencias. Extraerlo del fichero y no copiarlo a mano es lo que impide
que el banco siga dando verde sobre una versión vieja del algoritmo.

## Notificaciones

La shell es **el daemon de notificaciones de la sesión** (`org.freedesktop.Notifications`):
no hace falta mako/dunst/swaync, y si alguno está en `startup.kdl` hay que quitarlo.

Cuando llega una notificación, el **pill se transforma en un banner** con:

- **Icono redondo (40 px)** de la app cuando viene como ruta, recortado a
  círculo con una máscara donut; si la app no manda icono, un **chip circular**
  translúcido con la inicial.
- **Anillo de cuenta atrás** (trazo 3 px) concéntrico al icono: se vacía desde
  las 12h en sentido horario durante la duración del banner (progreso 1 → 0,
  lineal). Su color es el de urgencia: **acento** por defecto, **rojo
  `#ff8f8f`** en crítica y **tenue** en baja.
- **Título en negrita y cuerpo en una línea**, con el radio propio
  (`islandNotifRadius`) para mantener el look "píldora".

Se cierra solo a los `notifyDuration` ms (o con el `expire-timeout` de la app
si lo envía, con un tope de 20 s), con un **clic** o al llegar otra cosa
(OSD/notificación), porque lo último gana (igual que audio↔brillo).

> **Un panel se apaga con el estado, no con su propio flag.** La notificación
> (`root.notif`) le gana a **todos** los estados sin excepciones, así que un
> contenido que se visibilidad solo con su propio booleano se queda puesto
> durante el morph y se pinta **encima** del banner. Para el grabador los dos
> paneles (config y control) usan `recShown`, que es literalmente el `when` de su
> estado (`root.record && !root.osd && !root.notif && …`): una sola fuente para
> «el grabador está ganando», de modo que el panel no puede quedar puesto en un
> morph en el que su estado ya ha perdido, y vuelve solo cuando el banner se baja.
> Lo mismo hacen las caras del pill (`faceBox`), que ya se apagaban con `root.osd`.

> **Las superficies con morph son excluyentes, y eso lo hace cada `open()`.**
> Energía, fondos, lanzador, ajustes, vista «hoy», panel del temporizador y panel
> del grabador se relevan en el MISMO pill, así que solo una puede estar a la vez.
> Los `when` de `Island.qml/states` son independientes —el orden de la lista no da
> precedencia: gana el primero que cumple—, y cada uno niega a las demás, de modo
> que con dos a la vez no cumple **ninguno** y el island se queda con los valores
> de base, que son los del pill en reposo: la superficie se desaparecía de la
> vista **sin cerrarse**, y al cerrar la otra volvía sola. Eso era exactamente el
> «se queda pillado» de abrir el selector de fondos con el panel del grabador
> puesto, y por eso la lista de `close()` de cada `open()` es funcional y no
> decorativa: `Wallpapers.open()`, `Power.open()`, `Launcher.open()`,
> `Panel.open()` y `Today.open()` tienen que llamar a `Chrono.closeAll()` y
> `Record.closeAll()` (y `Record.openOptions()` a `Chrono.closeAll()`, que antes
> se olvidaba). Lo que falte no lo ve el `qmllint`: se ve en vivo, y por eso la
> regla está escrita en el propio bloque de estados, que es donde se ve el
> síntoma.

> **Implementación del anillo:** `NotifRing.qml` dibuja el arco restante con
> **Canvas 2D** (`ctx.arc()` nativo con antialias), desde la punta (12h + lo
> vaciado) en sentido horario hasta las 12h durante `bannerProgress`
> (1 → 0, lineal, sincronizado con `displayMs()`). Se usa Canvas porque en esta
> build de Qt los `ShapePath`/`PathArc` salían **pixelados** (y `PathArc` además
> dibuja la **cuerda** en lugar del arco). La máscara donut del icono sí sigue
> siendo un `Shape` (su borde sale suave); es negro con agujero circular
> (`OddEvenFill`) centrado con `anchors.centerIn` (sin el anchor quedaba
> anclado a la esquina de la caja).

Para probar desde un terminal:

```sh
notify-send "Título" "Cuerpo"
notify-send -u critical -a "App" "Crítico" "…"
```

Para lanzar una con icono y cuenta atrás completa vía D-Bus (gdbus):

```sh
gdbus call --session --dest org.freedesktop.Notifications --object-path \
  /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify \
  "app" 0 "/ruta/al/icono.png" "Título" "Cuerpo" '[]' '{}' 5000
# versión crítica (anillo rojo):
... "app" 0 "/ruta/al/icono.png" "Título" "Cuerpo" '[]' "{'urgency': <2>}" 8000
```

## Red: Wi‑Fi, cable y la IP estática

En la vista principal hay **dos fichas de red separadas**, una por soporte (antes
era una sola que se adaptaba a `Network.primary`):

- **Wi‑Fi**: está **siempre**. Clic **izquierdo** enciende/apaga la radio; clic
  **derecho** abre la hoja del Wi‑Fi.
- **Cable**: aparece **solo con cable enchufado**. No hay nada que encender (el
  cable se enchufa), así que las **dos** pulsaciones abren la hoja de la **red
  cableada** (un héroe con el nombre de la conexión, sus datos y su enlace
  «Avanzado ›»).
  Sin cable no se muestra: no habría conexión activa que editar y sería una ficha
  muerta.

Las dos hojas comparten estructura cuando hay conexión: **héroe** (icono + nombre
o SSID), **datos** de la conexión (interfaz, método, dirección en vivo, puerta de
enlace y DNS, solo lo que haya) y el enlace **«Avanzado ›»**. La hoja de Wi‑Fi
usa las mismas piezas que la cableada, así que las dos se leen igual.

> **Sin conexión, el bloque de datos NO se pinta** (ni una fila). El método por
> defecto es DHCP, así que sin este corte la hoja de Wi‑Fi desconectada enseñaba
> un «Método — Automático (DHCP)» que no era de nadie —y sin el «Avanzado», que
> exige conexión, no había forma de cambiarlo. Las filas se construyen solo con
> `activeConnection` puesta; antes de terminar la lectura tampoco se afirma el
> método (no se sabe aún, no es lo mismo que ser DHCP).

### La IP estática (Avanzado)

Las dos hojas de red (Wi‑Fi y cableada) saltan a una **misma** hoja de ajustes
IPv4, porque en NetworkManager la IP vive en el perfil de la conexión, no en el
tipo de enlace. Pero **cada hoja edita SU conexión** (no «la activa»):

- En Wi‑Fi, cada red **guardada** de la lista lleva un **engranaje** que abre sus
  ajustes IPv4. Así se le pone la IP estática a una red *sin* estar conectado a
  ella (se edita el perfil guardado). Además, con el **Wi‑Fi conectado** aparece
  arriba la fila **«Avanzado»**, que edita **la conexión Wi‑Fi** (ya no se exige
  que sea la que lleva el tráfico).
- Los perfiles wifi guardados que **no están a la vista** (fuera de alcance) no
  desaparecen: la hoja los lista al final, en su propia sección **«Guardadas»**,
  con su engranaje — y con la fila entera pinchable, que hace lo mismo. Sin eso,
  con el Wi‑Fi lejos no había forma de tocar la IP de **ningún** perfil guardado:
  los datos no se pintan sin conexión, el «Avanzado» pide Wi‑Fi conectado y el
  engranaje solo salía en el escaneo. Aquí no se "conecta" al pulsar la fila: la
  red ni siquiera está en el barrido y forzarlo solo daría un error a medias.
- Cada fila de **«Guardadas»** lleva además su **papelera**: **Olvidar** borra el
  perfil de NetworkManager y con él la contraseña guardada. Como eso es
  irreversible, no es un solo clic: la primera pulsación **arma** (la papelera
  pasa a ✓ y la frase de la fila cambia) y la segunda borra; a los 4 s se
  desarma sola, así que no queda nada armado si te vas sin confirmar. Borra
  **por nombre de perfil** —lo que pinta la fila— y no por SSID: si alguien
  renombró el perfil, no coincide y no se borra NADA, que es preferible a borrar
  algo que no es. Tampoco desconecta nada, porque esa sección solo lista lo que
  no está a la vista (y por tanto no está conectado). Es el mismo «Olvidar» que
  la lista de Bluetooth (`net.forget`).
- En cableada hay un enlace **«Avanzado ›»** que edita **la conexión cableada**.
  (El atajo «Wi‑Fi ›» que había aquí sobra: el Wi‑Fi tiene ya su propia ficha.)

Dentro hay dos píldoras: **Automático (DHCP)** y **Manual (estática)**. En Manual
aparecen dirección/prefijo, puerta de enlace y DNS, rellenos con lo GUARDADO en
el perfil. «Aplicar» guarda **y aplica**:

```sh
# lo que hace Aplicar. La conexión se REACTIVA: un cambio de IPv4 no entra en
# una conexión ya activa sin reiniciarla.
nmcli connection modify "<conexión>" ipv4.method manual \
  ipv4.addresses "<ip>/<prefijo>" ipv4.gateway "<gw>" ipv4.dns "<dns>" \
  ipv4.ignore-auto-dns yes
nmcli connection up     "<conexión>"
```

Volver a DHCP limpia lo estático (`ipv4.addresses '' gateway '' dns ''`) y
devuelve el DNS automático (`ipv4.ignore-auto-dns no`). **Cada hoja edita SU
conexión** —la de Wi‑Fi o la cableada—, no «la activa»: con cable + Wi‑Fi a la vez,
la IP del Wi‑Fi y la del cable se editan por separado aunque solo una lleve el
tráfico. Lo fija `Network.editTarget` («wifi»/«ethernet») al abrirse cada hoja: el
editor IPv4 solo mira la conexión de ESE tipo.

> En Wi‑Fi, reactivar la conexión es un **reconecte breve**: el precio de pasar
> de DHCP a estática o al revés. La hoja lo avisa con una nota al pie.

#### Editar una red guardada a la que NO estás conectado

El engranaje de la lista no pasa por `editTarget`: fija **`Network.editProfile`**,
el **nombre** del perfil, y la lectura busca ese perfil en `nmcli con show` (que
lista TODOS los guardados, activos o no) en vez de en `dev status` (que solo ve
los montados). Como ese perfil puede estar **inactivo**, hay dos cuidados:

- `Network.applyNeedsUp` es `false`: «Aplicar» guarda el perfil pero **no hace
  `nmcli connection up`**. Levantarlo lo **conectaría**, y eso no se ha pedido: se
  aplicará cuando te conectes. La hoja lo dice («Se guarda en el perfil…»).
- La cabecera y los datos se adaptan: sin dispositivo no hay interfaz que enseñar,
  así que se lee «Red guardada «X» (sin conectar)» y no aparece la fila de la
  interfaz ni la dirección en vivo.

Los dos objetivos (`editTarget` por tipo y `editProfile` por nombre) se leen en
**un solo proceso** que emite las dos listas con centinelas `#dev` y `#con`; el
objetivo solo decide qué lista se mira. Así una lectura ya en marcha sirve para
cualquiera de los dos y cambiar de hoja a media lectura no mezcla datos.

### Leer el perfil con `-t`, o el `--` se cuela como dirección

Los datos se leen con
`nmcli -t -f ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns con show`. El `-t`
**no es cosmético**: sin él, nmcli pinta los valores vacíos como `--`, y ese `--`
acabaría en el campo de dirección de un perfil DHCP. Con `-t` los vacíos salen
vacíos, y `unescapeNm` (que ya existía para el resto de lecturas) deshace el
escapado de `:` y `\`. La dirección **EN VIVO** (la que tiene la interfaz ahora,
la dé DHCP o la estática) se lee en el mismo proceso con `ip -4 -o addr`, tras un
centinela `#live`: así la hoja enseña lo que hay ahora además de lo guardado.

Para probar sin abrir el panel:

```sh
CONN="Mi conexión"
nmcli -t -f ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns con show "$CONN"
qs -c shell ipc call shell panelview wired   # abrir la hoja cableada
qs -c shell ipc call shell panelview red     # abrir la hoja IPv4
```

## VPN

El panel de ajustes trae una fila de VPN con su hoja. **Clic izquierdo** en la
fila conecta y corta; **clic derecho** abre la hoja con los datos del servidor.

```sh
# Conectar / cortar / alternar, o solo preguntar el estado
qs -c shell ipc call shell vpn on
qs -c shell ipc call shell vpn off
qs -c shell ipc call shell vpn toggle
qs -c shell ipc call shell vpn state

# Perfiles VPN guardados en NetworkManager (la forma de ELEGIR servidor)
qs -c shell ipc call shell vpn list            # relee la lista (un proceso)
qs -c shell ipc call shell vpn use  NL-FREE    # levanta un perfil
qs -c shell ipc call shell vpn drop NL-FREE    # lo baja
```

### Elegir servidor de verdad: los perfiles, no el cliente

El cliente de Proton **conecta siempre al mismo servidor**. Su "más rápido" lo
decide una sonda de latencia suya, así que es determinista: comprobado, tres
`protonvpn connect` seguidos y un `disconnect` + `connect` a mano devolvieron
**US-FREE#40 las cuatro veces**. Por eso la hoja **no tiene botón de "cambiar de
servidor"**: el 90 % de las veces no cambiaría nada, y el resto parecería un fallo
del panel. El plan gratis además rechaza toda selección (las seis vías):

| `protonvpn connect …` | Respuesta |
| --- | --- |
| `--country NL` | *Location selection is not available on the free plan* |
| `--city "Amsterdam"` | *Location selection is not available* |
| `NL-FREE#82` | *Server selection by ID is not available* |
| `--random` | *Random selection is not available* |
| `--p2p` | *P2P servers are not available* |
| `--securecore` | *Secure Core servers are not available* |

**La salida son los perfiles de NetworkManager.** Se descargan los `.conf`
WireGuard de los servidores Free desde la cuenta de Proton
(`proton.me/account` → VPN), se importan con `nmcli con import type wireguard file
X.conf` y a partir de ahí la hoja los **lista y levanta uno a uno**:

- **Persisten.** Los del cliente se crean al conectar y se borran al cortar;
  estos se quedan, y por eso son los únicos que se pueden elegir.
- La lista se lee **al abrir la hoja** (`refreshVpnProfiles`), no en el camino
  caliente: `nmcli con show` lista también todo el wifi, y eso cada 15 s para una
  lista que no cambia sola.
- Sin perfiles, la hoja **no esconde el bloque**: enseña el comando de importación.
  Una lista vacía sin explicación parece un fallo del panel, y esta es la única
  función que no se puede usar sin ella.

**Cambiar de perfil deja un instante sin túnel**, porque el *killswitch* de Proton
es de pago (`kill-switch off — Upgrade to enable`). El panel lo dice en la propia
cabecera de la lista, antes de elegir y no en letra pequeña al final.

### Dos rarezas del cliente, y por qué el código las esquiva

- **Si hay túnel, la respuesta es de `Network`, no de `Vpn`.** Una VPN de
  NetworkManager —el WireGuard que levanta `protonvpn-cli`, un OpenVPN, un
  IPsec— sale por el mismo `nmcli dev status` que el wifi y el ethernet, así que
  `Network.qml` la filtra en la consulta que ya hacía para el resto y expone
  `vpnActive` / `vpnDevice` / `vpnType`. **Cero procesos y cero temporizadores
  nuevos**: si la levanta otro cliente que no sea el de Proton, el tile se enciende
  igual.
  - `dummy` y `tun` quedan fuera a propósito. `dummy` es la interfaz del
    *killswitch* de Proton, que sale activada junto al túnel pero **no es** el
    túnel, y contarla encendería el tile estando apagado.
  - El túnel viaja como **último** campo de la línea porque trae su propio
    separador (`proton0|wireguard`) y hay que recombinar la cola: ver el aviso en
    `Network.onEnvData`.
- **`Vpn.qml` solo aporta lo que `nmcli` no cuenta**: qué servidor es, en qué
  ciudad, con qué protocolo y con cuánta carga; y las acciones, por
  `protonvpn`. Se lee al arrancar (por el *seed* de `shell.qml`) y al abrir la
  hoja, no en bucle.
- **`NetworkManager deja más de una VPN activa a la vez** (se comprobó activando
  dos perfiles), así que "cuál es *el* túnel" no es "la última de la lista": es la
  que tiene el **mismo dispositivo** que `dev status`. Lo decide
  `_pickActiveProfile`, y se vuelve a decidir cuando cambia `vpnDevice` para que
  dispositivo y perfil no se desincronicen.
- Las dos fuentes de túnel (cliente y perfiles) pasan por el **mismo**
  `actionProc`, con un `busy` común: con dos procesos se podría solapar un
  `protonvpn connect` con un `nmcli con up` y quedar dos interfaces WireGuard
  arriba sin que nadie lo hubiera pedido. Cambiar de perfil es **encadenado** —
  primero baja el que hay (con el cliente que lo levantó: `protonvpn disconnect`
  si es suyo, `nmcli con down` si es un perfil) y luego sube el nuevo.

### El cliente de Proton y el plan gratis

Las acciones del botón grande van por **`protonvpn-cli`**:

```sh
sudo pacman -S protonvpn-cli
protonvpn signin          # una vez, con la cuenta
```

**El plan gratis no deja elegir ubicación.** `protonvpn connect --country …`
responde *"Location selection is not available on the free plan"*, y eso es una
limitación del plan, no del panel. Por eso la hoja **no muestra una lista de
países**: sería prometer algo que el servidor no puede cumplir. En su lugar
conecta al servidor libre más rápido y lo dice en una línea.

Sin cliente instalado el tile **se atenúa y el clic no hace nada**, y la hoja
explica el comando exacto. `cliAvailable` nace verdadera y solo la lectura
inicial puede tumbarla, para que no parpadee atenuado al arrancar.

Los **perfiles** de NetworkManager funcionan sin `protonvpn-cli`: si no hay
cliente pero hay un perfil, el botón grande sigue siendo "Conectar"… pero no
puede hacer nada, porque los perfiles se levantan desde su fila. Por eso su
`canAct` es "hay túnel → apagar; no hay túnel → solo con cliente".

### Dos rarezas del cliente, y por qué el código las esquiva

1. **El código de salida no sirve.** `protonvpn disconnect` termina con **1** y
   escribe `Disconnected.` por **stderr** aunque todo haya ido bien
   (comprobado en terminal). Fiarse de `code != 0` llenaba el panel de errores
   fantasma; lo que sí es fiable es el texto, porque los fallos reales salen
   siempre como `Error: <motivo>`. El código solo se usa para el caso mudo.
2. **`disconnect` funcionando también es ruidoso.** Si no había túnel, dice
   `Disconnected.` igual. No es un error y por eso no se enseña.

---

## Menú de energía

Con `Mod+Shift+Q` el pill se transforma en un **menú de energía** con cuatro
botones circulares sin etiquetas — discos translúcidos con el icono, en el
mismo lenguaje visual que el resto de la shell (como el chip de la
notificación); al pasar el ratón el borde se ilumina con el acento
(el "anillo") y el botón crece ligeramente:

| Botón        | Comando (configurable)              | Default                    |
| ------------ | ----------------------------------- | -------------------------- |
| **Apagar**   | `powerOffCmd`                       | `systemctl poweroff`       |
| **Reiniciar**| `rebootCmd`                         | `systemctl reboot`         |
| **Suspender**| `suspendCmd`                        | `systemctl suspend`        |
| **Bloquear** | `lockCmd` ("" = la de la shell)      | pantalla de bloqueo (PAM)  |

- Los iconos son glifos **Font Awesome** de **Symbols Nerd Font** (power-off
  `0xF011`, rotate-right `0xF2F1`, moon `0xF186`, lock `0xF023`); **Apagar**
  se pinta en rojo por ser destructivo.
- **No se cierra solo**: el menú permanece abierto hasta que el usuario hace
  un **clic fuera de la shell** (un capturador transparente a pantalla
  completa lo cierra en cualquier clic fuera de la cápsula), pulsa
  `Mod+Shift+Q` otra vez, pulsa un botón o llega otra cosa (OSD/notificación):
  "lo último gana" igual que el resto de estados.
- Los `systemctl …` de sesión suelen ejecutarse sin contraseña (polkit de la
  sesión activa). **Bloquear** usa la pantalla de bloqueo de la shell (o
  `lockCmd` si se configura); el keybind `Super+Alt+L` de niri hace lo mismo.

## Pantalla de bloqueo

Con `Super+Alt+L` o el botón **Bloquear** del menú de energía, el pill se
transforma en la **pantalla de bloqueo** de la shell. No lanza un proceso
aparte: usa `ext-session-lock-v1`, el protocolo de sesión bloqueada de
Wayland, así que el componedor desactiva los atajos y ninguna ventana puede
taparla.

- **El gesto**: al bloquear, la caja central nace con la forma y la posición
  del pill del island (mismas medidas, mismo radio) y crece al centro de la
  pantalla mientras el contenido entra con un fundido; al desbloquear, la caja
  vuelve al pill y solo entonces se baja el bloqueo.
- **Contenido**: avatar con el usuario y saludo por hora, hora y fecha, la
  tarjeta de **media** (portada, título/artista, progreso con seek y
  controles — la misma figura que la burbuja del island), el **campo de
  contraseña** (con sacudida y mensaje si falla) y el estado de **red y
  batería**. SIN botones de energía: desde el bloqueo se entra, no se apaga
  (el login de SDDM sí los tiene, que ahí apagar tiene sentido).
- **Autenticación**: PAM (config `login`, la misma que usa `swaylock` por
  defecto en Arch) vía `Quickshell.Services.Pam`, sin binarios externos.
  `Enter`, el botón con la marca o un clic fuera devuelven el foco al campo.
- **Estado por IPC**: `qs -c shell ipc call shell lock state`.
- **OJO**: es un bloqueo REAL. Si la shell muere con la sesión bloqueada, el
  componedor deja la pantalla con su color de bloqueo (como un `swaylock`
  caído) y hay que recuperarse desde una TTY. Si el componedor no confirma el
  bloqueo (protocolo no disponible) la shell lo cancela sola.

## Selector de fondos

Con `Mod+Shift+W` el pill se transforma en el **selector de fondos**: un panel
grande (700×350) con un **buscador** por nombre de archivo y un **carrusel
horizontal** de previsualizaciones 16:9 de `~/Pictures/Wallpapers`
(`.jpg`/`.jpeg`/`.png`/`.webp`, cualquier tamaño). La carpeta se puede cambiar
con la clave `wallpaperDir` de `settings.json` (vacía = la ruta estándar).

- **Buscador**: filtra por el nombre del archivo (no distingue mayúsculas);
  la pequeña × lo borra. Si no hay resultados muestra un aviso; si la carpeta
  está vacía, el panel te dice qué ruta espera.
- **Carrusel**: la previsualización grande y centrada es la marcada; a los
  lados asoma la anterior/siguiente (clic en una asomada la centra). Se cambia
  de marcada con **las flechas ◀/▶ del teclado**, la **rueda del ratón** sobre
  el carrusel o los **chevrones** del panel. Es circular: al llegar al final se
  da la vuelta sin huecos. Todo se anima (mismo estilo que el morph).
- **Aplicar**: clic en la centrada o **Intro** → aplica el fondo con `swaybg` y
  cierra el panel. Antes de tocar nada se **comprueba que el fichero se puede
  leer** (si no, se avisa abajo y el panel se queda abierto con el fondo que ya
  había: `swaybg` no sale cuando no puede cargar la imagen, se queda vivo con la
  pantalla en negro). Solo entonces se mata el `swaybg` anterior y se arranca el
  nuevo, en su propia sesión (`setsid`, así sobrevive a reinicios de la shell) y
  **se comprueba después** que ha arrancado de verdad; solo entonces se guarda.
  Si aplicas el fondo que ya está puesto no se reinicia nada (era un parpadeo a
  negro). La marcada lleva un **anillo de acento**; el fondo aplicado, anillo +
  **punto de estado** en su esquina.
- El "fondo aplicado" es el **realmente en pantalla**: se lee de la línea de
  órdenes del `swaybg` vivo, no de `settings.json` (que es solo lo que la shell
  recuerda). Al abrir, la marcada salta a él; como el listado llega por proceso
  y suele llegar después de abrir el panel, el salto se repite cuando llega la
  lista, salvo que ya hayas movido la marcada tú.
- La elegida se guarda en `settings.json` (clave `wallpaper`) y se **reaplica al
  arrancar la shell** (si `swaybg` no está instalado, elegir fondo no hace
  nada). Al arrancar se mira primero qué hay realmente en marcha: si ya hay un
  `swaybg` con *otra* imagen (otra sesión, otro programa), esa es la que se
  adopta y se guarda, en vez de pisar lo que hubiera puesto otro.
- Cerrar sin cambiar: **Escape** o un clic en el hueco del panel fuera de las
  piezas. "Lo último gana" con el resto de estados
  (OSD/notificación/menú de energía): abrir otra cosa cierra el selector.
- **Teclado (Wayland/niri)**: mientras una de estas (selector o lanzador) está
  abierta la ventana toma foco **exclusive** (`WlrLayershell.keyboardFocus`),
  así que las teclas del panel funcionan **en cuanto se abre**, sin clic
  previo; al cerrar, el foco vuelve a `None` y las aplicaciones recuperan sus
  teclas (fuera de los paneles no se roba teclado nunca). Las flechas siempre
  cambian de marcada aunque el buscador tenga el foco (mover el cursor del
  texto se hace con el ratón).

## Lanzador de aplicaciones

Con `Mod+Space` el pill **se parte en dos mitades**: cada una sale disparada
hacia su **borde de pantalla** (izquierda/derecha), ambas **bajan por los
bordes** hasta abajo del todo y allí **se vuelven a juntar**; justo al
reunirse, la ventana expande el panel (760×560) **desde abajo hacia arriba**,
con un **buscador** arriba y una **lista vertical** con todas las aplicaciones
instaladas del sistema (fuentes `.desktop` de `/usr/share/applications` y
`~/.local/share/applications`). Los lista `Launcher.qml` en JS, sin icon-font:
icono del tema (o chip con la inicial si no hay icono) + nombre. Al cerrar
(`Esc` o clic fuera) la animación es la **inversa**: el panel se contrae hasta
la píldora, se parte en dos mitades que **suben por los bordes** y se vuelven a
juntar arriba.

- **Buscador**: filtra por nombre o por el comando `Exec`, sin distinguir
  mayúsculas; la pequeña × lo borra. Sin coincidencias muestra un aviso
  ("Sin resultados"). Al abrir, el buscador recibe el foco y se puede teclear
  directamente, como en el selector de fondos.
- **Lista**: cada app es una fila (icono a la izquierda, nombre a la derecha).
  El cursor se mueve con **↑/↓**, la **rueda del ratón** (una app por muesca) o
  el **hover** del ratón. Si hay más apps de las que caben, la lista sigue al
  cursor dejando **una fila de holgura** por delante (la siguiente app asoma
  antes de que la marcada toque el borde) y se desplaza **animada** (140 ms,
  `OutCubic`), no de golpe.
- **Abrir**: **Enter** o clic en la app. Las apps normales se lanzan con
  `gtk-launch <id>`; las marcadas `Terminal=true` (p. ej. `htop`) se abren con
  `Settings.terminalCmd` (por defecto `foot -e`) + su comando. El launcher se
  cierra al lanzar.
- **Cerrar sin abrir**: **Escape** o un clic en el hueco del panel fuera de
  buscador/lista. "Lo último gana" con el resto de estados
  (OSD/notificación/menú de energía/selector de fondos): abrir otra cosa
  cierra el launcher, y abrir el launcher cierra todo lo demás.
- **Teclado (Wayland/niri)**: igual que el selector de fondos (ver arriba):
  mientras el launcher está abierto la ventana toma foco **exclusive**, y al
  cerrar lo devuelve. Las flechas/Intro/Escape funcionan desde el primer
  momento, con o sin el buscador enfocado.
- La lista de apps la construye `Launcher.qml` en JS, leyendo los `.desktop` con
  un `FileView` reutilizado: **~25 ms** por escaneo (antes eran ~213 ms y ~48
  subshells, uno por app, solo para buscar el icono). Se re-escanea en tres
  momentos: **al arrancar la shell**, **cada vez que se abre el lanzador**, y
  cada 2 minutos **mientras está abierto**. No hay re-escaneo periódico con la
  isla cerrada: nadie vería el resultado. Si instalas un programa con el
  lanzador abierto, aparece en el siguiente ciclo; en cualquier caso,
  `qs -c shell ipc call shell launcher refresh` lo fuerza al momento.

## Temporizador / cronómetro

`Mod+Shift+T` abre la **config** dentro de la cápsula central. Al pulsar ▶ el panel
se recoge y la cuenta pasa a ser una **cara del pill**, exactamente como la del
grabador: se pone también si había otra cara elegida con la rueda, porque lo que se
enciende es lo que se ha pedido mirar; con la cuenta ya en marcha, el mismo atajo abre su panel de **control**
(así que alterna entre los dos). `Mod+Ctrl+T` es la vía rápida: arranca o pausa
al instante con la última configuración, sin abrir nada.

Antes la cuenta vivía en una burbuja satélite propia, con su píldora de 116×36 al
lado de la de medios y su panel de 260×200. Se quitó: el grabador ya enseña su
cuenta en el pill central y tener la del temporizador en una burbuja obligaba a
mirar a un lado y a cederle el sitio a los medios. Ahora todo lo del temporizador
está en el pill, y la fila de burbujas se queda con la de estado y la de medios
(el indicador de espacios ya no es burbuja: es el aviso transitorio del pill).

El clic en el reloj **no** abre nada del temporizador: a la izquierda es «hoy» y
ya está, y con la cuenta a la vista es un **display, no un mando** (igual que la
cara de la grabación): para controlarla está el panel de `Mod+Shift+T`. Hubo un
clic derecho que abría esta config, y se quitó porque no lo dispara nadie a
propósito, solo por inercia al hacer clic derecho en cualquier parte de la
pantalla.

- **Config (en el pill, 320×172)**: título + interruptor de sonido
  (`ph-speaker-high` / `ph-speaker-slash`, alterna `timerSound`) + chip de modo
  (clic = alternar cuenta atrás ⇄ cronómetro), el número grande —**un campo, no
  una etiqueta: clic para escribirlo en tres cajas de horas, minutos y
  segundos**— que **siempre enseña las tres unidades** (`00:05:00` con 5 min
  puestos) y **apaga solo las de relleno**, en el número y en las cajas, con steppers
  `−`/`+` a los lados y la fila de presets + el botón
  «Empezar». Hay **cinco** presets en cada modo, que es lo que entra en la fila
  junto al botón: minutos en cuenta atrás (`1m 5m 15m 45m 1h45`) y en cronómetro
  lo que se mide una sesión (`15m 30m 1h 1h45 2h`). En el cronómetro sin objetivo
  no se ofrecen y el hueco lleva la explicación «libre · cuenta hacia arriba».
  Con cinco fichas el aire de cada una es de 12 px y el hueco entre ellas de 3
  (con «1h45» de 26 px, con los 20 px de antes no entraban).
- **Control (en el pill, 320×172, el otro contenido del mismo estado)**: la
  cuenta en grande, la barra —**arrastrable = Delay**, que mueve el plazo a mano
  en cuenta atrás y el final de la sesión en cronómetro, y el reloj o el cronómetro
  siguen desde ahí—, y reiniciar / pausa-reanudar / cancelar. Terminado, el botón
  central pasa a ser un ✓ para descartar el aviso. Los cuatro botones usan iconos
  de `Phosphor-Bold` (↺ `ph-arrow-counter-clockwise`, ▶, ✕ `ph-x`, ✓ `ph-check`),
  el mismo idioma de iconos que el reproductor; no hay signos de texto sueltos.
  Los tres bloques —cabecera, cuenta y controles— se anclan a un borde, nunca a una
  `y` suelta con su `topMargin`, así que reparten el alto sobrante solos. Y por
  eso sus dos mitades miden lo mismo (320×172): son contenidos del MISMO estado
  del pill y se sustituyen en el sitio, así que no pueden medir distinto —el alto
  sale de `Settings.islandTimerWidth/Height`, no de una constante compartida—.
  Con el grabador coincidía, y ya no: el grabador creció a 380×230 cuando hubo
  que poner nombre a sus ajustes, y cada uno lee su clave.

El estado es de un solo servicio (`services/Chrono.qml`), con tres banderas: las
dos superficies, `configOpen` (la config) y `expanded` (el control), y `active`
(hay cuenta: la cara del pill existe). Abrir cualquiera de ellas aplica «lo
último gana» con el resto de la shell, y abrir una cierra los paneles del
grabador y al revés: los dos nacen del mismo pill, así que dos banderas a la vez
serían dos paneles «abiertos» con uno solo en pantalla.

### El número se escribe en tres cajas, y el cronómetro ya tiene final

El número grande del panel **no es una etiqueta**: al clic se sustituye por
**tres cajas de dos cifras —horas, minutos y segundos—**, como las de un reloj, con
dos puntos entre medias. Tres cajas y no texto suelto porque el campo anterior
obligaba a traducir la idea a la forma que entendiera el parser (`1:30`, `90m`,
`1h30`…), y un reloj ya dice «1:30» sin que nadie lo traduzca. Y con cajas ya no
hay nada que no se pueda escribir: no hace falta rechazar ni avisar de nada, que
era justo el problema del campo —tragar `3hh` y cerrar en silencio deja la cuenta
en un valor que nadie pidió—, así que `closeEditor()` se quedó sin camino de fallo.

| Tecla | Qué hace |
|---|---|
| `0`-`9` | rellena la caja enfocada y, al llegar a dos cifras, salta a la siguiente: `0130` es 1 h 30 min |
| cifra con la caja llena | la **sustituye** en vez de pegarse: tras `07`, un `3` deja `03`, que es lo que espera quien ya había escrito «7» |
| más de dos cifras | se para en el tope de su unidad: 75 min quedan en 59 y 30 h en 23. El tope se ve; no se lleva en silencio a la unidad de al lado (para 3 h se escribe `03`) |
| Retroceso | la caja vuelve a `00` y, si ya estaba en `00`, salta a la anterior y la vacía. Nunca queda una caja vacía |
| ← → | mueven el foco de una caja a otra, y no se salen por los extremos |
| ↑ ↓ | suben o bajan **la unidad enfocada** haciendo el acarreo: 59 min ↑ son 1 h 00 min |
| Intro · Escape | aplican y cierran · cancelan y cierran |

Un clic fuera —los `±`, el chip de modo, ▶ o el hueco del panel— guarda y cierra.
Eso incluye los `±`: si no, teclear 1 h 30 y luego `+` sumaría el paso al valor
antiguo en vez de al nuevo. Los presets se ocultan mientras se escribe.

Cada caja es un `TextInput` **de solo lectura**, con el texto puesto por el panel:
así no depende de en qué orden repartan la tecla el `Keys` y el campo, y el panel
escribe siempre lo mismo que ve. La lógica vive en el panel (una sola copia) y no
en el componente, que es un `component Casilla` en línea: una componente en línea
no ve el ámbito exterior, así que cada caja avisa con la señal
`tecla(indice, evento)` y el panel decide. El brillo de los dígitos dice dos cosas
a la vez, y por eso son tres intensidades y no dos: la caja enfocada va a pleno
brillo (es donde se está escribiendo, y el texto se sustituye entero, así que no
hay ni cursor ni selección que lo digan), una caja **a `00` se apaga del todo** —
de esa parte de la cuenta no hay nada escrito, que es justo lo que hay que ver de
un vistazo— y una con un número puesto se apaga un poco, para no competir con la
que se está escribiendo. La raya de debajo sigue marcando el foco, en color de
acento. Las tres miden 44 px y ocupan 152 de los 190 que tiene la fila, con hueco
de sobra entre ellas para los dos puntos, que no chocan con los `±` de los lados.

El parser no se ha tirado: `Chrono.parseTime`, `applyTyped` y `parseHint`
siguen vivos, pero **solo para el IPC** (`timer 90m`), que escribe sin pasar por
la pantalla. El panel ya no los llama y sus comentarios lo dicen, para que no se
lean como el camino vivo.

**El mismo número significa una cosa u otra según el modo**: en cuenta atrás es
la duración, en cronómetro es el **objetivo**. Todo lo que escribe un número —los
presets, los `±`, las cajas, el teclado y el IPC— pasa por `Chrono.setValue()`, así
que ninguno de esos sitios necesita preguntar en qué modo está la cuenta. Por eso
los presets cambian de unidad con el modo (minutos / lo que mide una sesión) y el
paso de los `±` también: un minuto por debajo de 10 min, cinco hasta la hora, media
hora por encima, y una hora entera en cronómetro. Con paso fijo de un minuto, de
5 min a 3 h eran 175 clics.

El cronómetro con objetivo (`timerTargetSec`, 0 = sin objetivo = el cronómetro de
siempre) **cuenta hacia él y al llegar suena el mismo aviso de fin que la cuenta
atrás**. Al terminar enseña el tiempo que duró —no 00:00— porque en un
cronómetro lo que se congela es lo transcurrido, que es justo lo que se miraba.
El objetivo va en un ajuste **aparte** de `timerLastSec` y no un `durationSec`
renombrado: los dos modos se alternan sin borrarse el uno al otro, así que guardar
en uno el valor del otro lo machacaría. Con el objetivo aparte se pasa de «café de
5 min» a «sesión de 3 h» y se vuelve, y cada uno recuerda lo suyo.

### El 1 h 45 de serie, y el gris de lo que no está escrito

La cuenta atrás enseña **01:45:00 aunque no se haya configurado nada**: el 1 h 45
es el valor de serie, no una cuenta que escribió nadie. En el disco, en cambio, no
se toca nada hasta que decidas algo (`timerSecUntouched`), así que el valor que
hubiera guardado —los 5 min de fábrica en una instalación nueva— no se pierde:
vuelve cuando eliges su ficha.

Lo importante es **dónde** se sustituye el 5 min por el 1 h 45: en
`Chrono.durationSec`, y no en el color del número del panel. Si fuera solo una
cosa de pintar, el panel enseñaría 1:45 y ▶ arrancaría los 5 min guardados, que es
el peor fallo que puede tener un reloj. Yendo en el servicio, lo siguen todos los
que leen la duración: la cuenta, el total de la barra, el IPC (`timer state` lo
dice: `dur=1h45(serie)`).

La marca se apaga en cuanto se escribe un valor por cualquier vía —una ficha, un
`±`, las cajas, el teclado o el IPC— y `setDuration()` guarda el número **antes**
de apagarla. Ese orden no es un detalle: si se apagara primero, elegir el 1 h 45
de serie estando ya en 1 h 45 no escribiría nada en el disco y el panel saltaría
del 1:45 al 5 min. Y es una marca y no una comparación con el 300 de fábrica
justamente por eso: elegir 5 min a propósito es una cuenta tuya, no la de
fábrica.

El cronómetro no hereda la oferta: su ajuste es el objetivo, y sin objetivo sigue
siendo el cronómetro libre de toda la vida (con su «libre · cuenta hacia arriba»).

**Las tres unidades salen siempre, y en gris solo lo que no tiene nada delante**.
Las dos cosas van juntas porque son la misma idea: apagado significa «aquí no hay
nada escrito», no «esto vale cero». En un reloj de cuenta atrás la hora no es un
dato opcional, es la que va delante, así que con 5 min puestos se ve `00:05:00` y
no `05:00`: esconderla y enseñarla según el valor hacía que el número cambiara de
ancho cada vez que se cruzaba la hora.

Lo apagado es **el cero de relleno**, y se decide mirando lo que hay a la
izquierda, no el cero a secas:

| valor   | número      | apagado               |
| ------- | ----------- | --------------------- |
| 45 s    | `00:00:45`  | hora y minutos        |
| 5 min   | `00:05:00`  | hora                  |
| 1 h     | `01:00:00`  | nada                  |
| 1 h 45  | `01:45:00`  | nada                  |
| libre   | `00:00:00`  | las tres              |

O sea, en `01:00:00` no se apaga nada aunque haya dos ceros: las horas **sí**
están puestas, y esos minutos y segundos valen cero de verdad. El gris no depende
de quién puso el número: un 5 min puesto a mano se ve igual que el 1 h 45 de
serie. El cronómetro libre va entero apagado, que es lo que significa un número de
cortesía en el que no hay nada escrito.

Las tres cajas del editor hacen **exactamente lo mismo**, y no por parecido sino
porque leen la misma cuenta: se apaga la unidad de relleno, y la enfocada va a
pleno brillo (es donde se está escribiendo), una con número puesto se apaga un
poco. Enseñar tres intensidades era necesario porque las cajas compiten entre sí
por la atención, cosa que el número grande no tiene.

El número grande no puede ser un `Text` solo para esto, porque el color es de la
línea entera: son tres `Text` en un `Row`, y `Chrono.parts()` devuelve las tres
unidades troceadas con un `off` cada una (`totalParts`). `fmt()` no cambia y sigue
omitiendo la hora cuando es 0, porque lo usan la cara del pill, el IPC y la
barra, que quieren el string entero; solo el panel usa `parts()`. La concatenación
de los trozos es exactamente el número entero, y hay una prueba que lo recorre
para que no se separen nunca. El `off` de una unidad es además la **misma regla** que la de
las cajas, comprobada sobre 395 valores: las dos superficies tienen que apagar lo
mismo, o el número y el editor estarían describiendo cuentas distintas.

La `MouseArea` del clic va como **hermana** del `Row` y no dentro: dentro, con
`anchors.margins` negativos, el `Row` se queda sin colocar (ancho 0 y los trozos
superpuestos en x 0), porque su tamaño se deriva del del `Row` y el del `Row` del
suyo, y un positioner no puede depender de la geometría de sus hijos.

El **Delay también sirve en cronómetro**, y para otra cosa: en cuenta atrás mueve
el plazo dentro del total de la ronda, pero en cronómetro no se puede mover el
tiempo transcurrido (eso ya pasó), así que mueve **el final** —«dame veinte
minutos más» o «termina ya»— y para eso el tope es el máximo del reloj y no el
total de la ronda, que solo dejaría acortar. Arrastrarlo a 0 remata la cuenta, con
o sin sonido. Sin objetivo la barra no es arrastrable, porque no hay final que
mover.

Un detalle de QML que costó encontrar: `Keys` de un **ancestro** también ve las
teclas que van al item que tiene el foco, así que sin apagar todos los handlers
del panel al abrir el editor, el `1` de las horas se comería el atajo de cuenta
atrás y RePág cambiaría la duración a media palabra. Lo mismo con el guardia de
foco, que roba el foco cada 60 ms: se apaga mientras se escribe.

### El aviso de fin: sonido

Al llegar a 0 suena `sounds/chrono-done.wav` y la cuenta del pill se queda en
rojo latiendo hasta que se descarte. Hay **cuatro caminos al final y todos suenan**:
el reloj (`_finish()`, en los dos modos), el Delay arrastrado a 0 en marcha (el
plazo pasa a ser el presente y lo remata el tick siguiente) y el Delay a 0 en
pausa, en cada modo. Los dos últimos se marcan a mano en vez de llamar a
`_finish()`, y no por pereza: en cronómetro `_finish()` sumaría el tramo desde el
último arranque, y con la cuenta pausada una hora añadiría esa hora, que no se
contó nunca. Ese camino se me olvidó al escribir el sonido y está en el código
como aviso.

El sonido **es de la shell, no del sistema**: el WAV va en el repo y lo genera
`scripts/make-chime.py` (Python sin dependencias: `struct` y `math`). La
alternativa era `canberra-gtk-play` con el tema de freedesktop, que está en
casi todas las distros pero no en todas, y cuyo `bell.oga` es un ding genérico.
Mismo criterio que con los iconos: si la shell lo necesita, lo trae.

Dos notas, 880 Hz y 1318.51 Hz separadas 170 ms, casi seno puro con un segundo
armónico flojo (cristal, no campana: se oye por encima de la música sin
crujir). El ataque son 3 ms y la cola cae exponencialmente con un fundido
final de 80 ms, porque cortar una cola exponencial en seco hace un clic, que en
un aviso es justo lo que no se quiere. Regenerarlo:

```sh
python3 scripts/make-chime.py
```

Se dispara con `pw-play`, no con `SoundEffect` de QtMultimedia: aquel carga el
WAV entero en memoria para poder aplicarle volumen y pitch, y aquí solo hace
falta oírlo una vez. `pw-play` va por la pila de PipeWire, la misma por la que
sale el resto del audio, así que respeta el sink por defecto sin código extra.
Si algún día faltara el fichero, `pw-play` falla en silencio y la cuenta del pill
sigue avisando en rojo, que es el aviso que no puede fallar.

`timerSound` (booleano, por defecto `true`) lo apaga; con él apagado la cuenta
sigue avisando, pero callada. Es un ajuste de la shell, no el mute del sistema:
el mute del sink ya silencia esto solo, porque `pw-play` reproduce por ese mismo
sink. Se llega con el interruptor de la config o a mano en `settings.json`.

### La fila son dos burbujas, y los espacios viven dentro del pill

La fila es `[medios] [pill] [estado]`: dos burbujas y el pill en el medio. Antes
eran cuatro, porque el grabador y el temporizador tenían cada uno su burbuja con
la cuenta dentro, y después tres, porque el indicador de **espacios de trabajo de
niri** ocupaba la **ranura de honor** —la pegada al pill— con la de medios por
fuera. Ese indicador ya no existe como burbuja: es un **aviso transitorio DENTRO
del pill** (ver «Espacios de trabajo»), así que la fila se queda en dos burbujas
permanentes y nada más que recolocar cuando una nace o muere.

La `x` de los medios sigue siendo una **binding pura**, sin `Behavior`, y eso
sigue siendo deliberado por el mismo motivo de siempre: el destino ya se está
moviendo (el ancho de la burbuja se reparte frame a frame durante los 380 ms de su
morph, y el del pill mientras crece), así que un `Behavior` encima no suavizaría
nada, solo PERSIGUE —la burbuja iba unos px por detrás y llegaba al resto de
golpe, y con música puesta se notaba al desplegar cualquier cosa—. Sin `Behavior`,
`x` es función exacta del ancho en cada frame y los bordes se mantienen separados
8 px en todo momento.

La `x` de la de estado (la de la derecha) nunca necesitó nada de esto: está a
`island.x + island.width + 8`, así que si el pill se estira simplemente se mueve
con él. Y cuando el aviso de espacios ensancha el pill (con muchos espacios), la
de medios lo sigue en vivo igual que durante un OSD: el aviso es territorio del
propio pill, no compite por la fila.

> `PanelCatcher` replica la geometría de las siluetas abiertas para saber qué zona
> es «dentro» y no un clic fuera. El temporizador y el grabador ya no tienen
> silueta propia: sus dos paneles nacen del pill, así que cada uno usa `timerX` y
> `recordX` con sus medidas de `Settings`. Antes el panel de opciones del
> temporizador vivía en la burbuja y su silueta tenía que ser
> `islandX − 8 − Chrono.panelWidth` **exacta**: cuando la cuenta estaba en la
> ranura exterior quedaban 44 px de panel sin excluir, y pulsar en su borde
> derecho cerraba el panel a sí mismo.

### La cara del temporizador en el pill: anillo de 22 y la cuenta al lado

La cuenta vive en una **cara del pill** (`Island.qml/faceBox`), la misma que usa
la grabación, y no en una píldora aparte: así se leen igual las dos sin mirar
cuál es cuál, y el reloj se aparta cuando hay cualquiera de las dos.

El grupo es un anillo de **22 px** con el glifo del modo dentro (reloj de arena en
cuenta atrás, `ph-timer` en cronómetro), 9 de separación y las cifras a 19 px. El
anillo **es** el indicador de progreso, no un raíl suelto: es el mismo lenguaje
visual que la batería y la pista, donde el anillo mide «cuánto queda», y
`Chrono.progress` lo mueve en vivo. Los 22 px son menores que los 28 que llevaba
en su burbuja porque ya no comparte sitio con nadie en la fila y sí el alto con
las cifras.

Mientras corre, el anillo late; al llegar a 0 la tinta entera del grupo —anillo,
glifo y cifras— se pone en `#ff8f8f` y sigue latiendo hasta que se descarte, el
mismo rojo de aviso y el mismo remate que la cara de la grabación.

**Una a la vez, y no dos dentro del pill.** Grabando y con el cronómetro en
marcha hay dos cuentas, y el pill enseña **una**: la de la grabación, que es la
que no se puede perder, por la prioridad del modo automático. La del temporizador
no se pierde —la sostiene `Chrono.active`—, solo se enseña: una muesca de rueda
la trae y otra la deja, y al pararse la grabación se vuelve sola al modo
automático, que la devuelve a la vista. Meter las dos dentro del pill era lo otro,
y obligaba a que el ancho creciese —los dígitos cambian de ancho («09:59» →
«10:00») y el del texto depende de la altura del island, así que el ancho
tendría que salir de **medir** los dos grupos y no de una constante— y a
repartirlas por el centro a mano. Con un ciclo de tres no hace falta nada de eso:
**el pill en reposo vuelve a medir siempre lo mismo**.

### El reloj nunca acumula

No hay `elapsed += dt` en ninguna parte: se guarda un **plazo** (`_deadline`) y
el resto se deriva de él con la hora actual, así que un frame perdido, un cambio
de hora del sistema o un suspender/reanudar no descuadran la cuenta. El valor sale
de `Date.now()` —nunca del `SystemClock` de `Time.qml`, que va con precisión de
**minutos** y además solo refresca al cambiar de minuto—. El `Timer` de 200 ms
solo fuerza la reevaluación de las bindings que lo leen, y **solo corre con la
cuenta en marcha**: es el único polling de la shell junto al de la posición
MPRIS y al del grabador, que es el mismo patrón por el mismo motivo.

> **Todos los instantes del reloj son `real`, nunca `int`.** El `int` de QML son
> 32 bits con signo (±2,1e9) y una marca de tiempo en ms ronda los 1,79e12: al
> guardarla en un `int` el valor da la vuelta, `_deadline − now` sale negativo, el
> reloj se da por vencido al instante y la cuenta muere nada más arrancar.

La duración y el modo se leen de `settings.json` y se escriben siempre por
`Settings.set` (igual que `Notifications.muted`), nunca asignando la property:
así una recarga del JSON los actualiza en vez de dejarlos congelados. Y lo que
**queda** se deriva del total mientras la cuenta no ha empezado, de modo que el
número y la barra del panel no pueden descuadrarse de la duración.

## Grabación de pantalla

`Mod+Shift+R` abre la **config** dentro de la cápsula central. Al pulsar el
círculo de grabar el panel se recoge y **el pill entero se pone a la cuenta**: el
punto rojo sustituye a la hora y se queda mientras la grabación siga viva; al
parar, el ✓ se retira solo a los tres segundos y el pill vuelve a donde hubiera
—la hora si no hay nada más en marcha, o la que apuntara la rueda si la hubo—. La
**rueda del ratón o del
touchpad sobre el pill mueve la cara** por la línea de las tres (grabación →
temporizador → hora, y solo pasan las que existen), hacia delante o hacia atrás
según el gesto y una vez por gesto —el touchpad manda una ráfaga de eventos en
vez de uno—, que es lo que permite mirar la hora sin perder de vista que se está
grabando. Con una grabación ya en marcha, el mismo `Mod+Shift+R` abre el panel de
**control**. `Mod+Ctrl+R` es la vía rápida: grabar o
parar al instante con la última configuración, sin abrir nada.

> No hay burbuja del grabador, y es a propósito. La cuenta es el único dato que
> cambia frame a frame, así que va en el sitio donde ya se mira de reojo —el
> pill— y no en una cuarta burbuja que además tendría que ceder sitio a las otras
> tres. El grabador entero cabe en el pill: config, cuenta y control, con dos
> superficies y **un solo estado** (`root.record` es `menuOpen || expanded`), así
> que abrir el control no mueve el pill: se recorta la config y entra el otro
> contenido, con las mismas medidas. El temporizador es **exactamente el mismo
> caso** y por eso se hizo igual (`root.timer` es `configOpen || expanded`): dos
> servicios con la misma forma no pueden vivir de dos maneras distintas. Las
> medidas sí se separaron —el grabador 380×230, el temporizador 320×172, que
> coincidían porque coincidían—: cada estado lee su propia clave. La rueda va en `onWheel` del `MouseArea`
> del pill, no en un `WheelHandler` aparte, porque allí no hay nada que compita
> por el gesto; y lo que cuenta es el gesto entero, no sus eventos
> (`WheelGesture`, ver «La rueda cuenta gestos, no eventos»).

- **Config (en el pill, 380×230)**: modo, obturador y ajustes ocupan filas
  separadas, para que elegir «Pantalla» o «Ventana» no se confunda con grabar.
  El modo se escoge entre tres fichas pequeñas con glifo y nombre; la activa se
  distingue con el acento. Debajo, el **obturador circular** (punto rojo para
  iniciar, ✕ para parar) tiene su propia zona y su etiqueta cambia a «Iniciar
  grabación», «Seleccionar región» o «Seleccionar ventana». La instrucción de
  selección queda debajo, fuera del botón. En el pie, tras la raya, FPS se elige
  en tres chips y los dos sonidos tienen botones con glifo y nombre. En Ajustes
  admite 340..520 × 224..280; el contenido se centra entre cabecera y pie para
  evitar solapes.

  El control durante la grabación mantiene el tiempo grande y centrado, con el
  nombre del archivo debajo. En la fila inferior están micrófono, pausa/reanudar
  y parar como controles separados; el de parar tiene el acento de grabación.
  Al terminar, aparece «Descartar». El micrófono sigue siendo modificable en
  marcha; audio del sistema y FPS quedan bloqueados porque pertenecen al proceso
  que ya escribe el vídeo.

El estado es de un solo servicio (`services/Record.qml`) con las mismas tres
banderas que `Chrono`: `menuOpen` (la config), `expanded` (el control) y `active`
(hay algo que grabar o ya grabado). El reloj es **el mismo patrón**, sin
acumular (`_startedAt` + `_frozen`, un tick de 200 ms solo mientras corre), y el
formateador es una copia del de `Chrono` a propósito: la cuenta del grabador y la
del cronómetro se leen igual sin mirar cuál es cuál.

**El grabador no tiene cara: al encender, se la lleva puesta.** La elección de qué
cara enseña el pill es de las tres, así que vive en `services/Faces.qml` (ver «Las
tres caras del pill»); este servicio hace con ella dos cosas, y las dos son suyas:
`Faces.pick(1)` al arrancar y `Faces.relayTo(1, 3000)` al parar. Lo primero es la
misma regla que la cuenta al encenderse —**lo que se enciende es lo que se ha
pedido mirar**— y por eso el relevo de arranque de 4 s que hubo antes ya no hace
falta: la cara se quedaba cuatro segundos y volvía a donde hubiera, que con una
cara elegida a mano solo servía para taparla. Lo segundo sí tiene que ser un
releve, y con seguro: el ✓ se enseña con la grabación ya apagada, cuando su cara ya
no existe, así que no puede ser elección de nadie. **Cualquier gesto del usuario lo
cancela** —la rueda, por `Faces.pick()`, y el clic del pill, por `Today.open()` →
`Faces.openHour()`—, porque a partir del primer gesto no es un `Timer` quien decide
a qué se mira: un relevo que se pone encima de otro se lo lleva por delante, y el
del clic va por su cuenta (`Faces.relayTo()` escribe el relevo sin preguntar cuál
había).

Y el **descarte del ✓ no tira la elección**, solo acorta el relevo
(`Faces.endRelay()`): `start()` pasa por `dismiss()` cada vez que se empieza a
grabar otra vez, así que con el `clear()` de antes una cara elegida con la rueda se
perdía sin que nadie la hubiera vuelto a tocar. `endRelay()` tiene además un
guardio de «si no hay relevo, no hagas nada», porque `prev` es de memoria y
restaurarlo sin relevo devolvía el pill a una elección vieja.

**Al parar bien no queda ninguna pantalla de «guardado».** `_settle(true)` cierra
el panel y devuelve `active` a false en el acto, así que `Mod+Shift+R` vuelve a
abrir la **configuración** (y el pie se desbloquea entero —fotogramas, micrófono
y audio—, que es lo que toca: lo grabado ya está cerrado y lo que se toque ahí es
para la siguiente grabación). Lo que confirma el final es el **aviso del escritorio** —«Grabación
guardada» con el nombre del fichero debajo, que es lo único que no se sabría de
otra manera— más el ✓ de
la cara del pill, que se retira solo a los 3 s. Dejar el panel de control puesto
con su chip «Guardado» decía lo mismo otra vez, y como el aviso hace
morphificar el pill a banner los dos textos caían uno sobre el otro.

El punto rojo de la cara de grabación es **un círculo dibujado, no un icono**, y
con tres estados y no solo tres colores: relleno rojo y latiendo grabando, aro
rojo vacío en pausa, aro con ✓ recién parado. Un punto de 18 px que cambia de
rojo a gris se lee mal, y además el latido es una animación de `scale`, cosa que un
`Text` con un glifo dentro no puede hacer bien porque el glifo no escala desde su
centro. El latido va sobre el `scale` del punto y no sobre el de la fila, que ese
ya lo maneja el `Behavior` del cambio de cara: dos animaciones sobre la misma
propiedad se pelean.

### Por qué `wf-recorder` y no `ffmpeg` a secas

Porque `wf-recorder` habla con el compositor por el **protocolo de
screencopy**: los fotogramas llegan como buffers de GPU y con `-c h264_vaapi` los
codifica la propia GPU sin bajar nunca a CPU. En niri eso es Intel (niri renderiza
en `/dev/dri/renderD129`, el i915; la NVIDIA de la otra tarjeta la ignora), así
que el vídeo se codifica en la misma GPU que dibuja y no hay copia entre GPUs.
`ffmpeg -f x11grab` tendría que recibir los fotogramas por la vía de XWayland y
decodificarlos en CPU para volver a codificarlos.

La orden que se lanza es:

```
wf-recorder -f <fichero> -c h264_vaapi -b 0 -r <fps> -o <output> \
            [-a@DEFAULT_AUDIO_SINK@.monitor --audio-backend=pulse] \
            [-g "<x>,<y> <W>x<H>"]
```

…y en modo **ventana** no se lanza esa, sino esta otra (el porqué, en «Grabar una
ventana»):

```
niri-window-rec --window <id> --output <fichero> --fps <fps> \
                [--audio @DEFAULT_AUDIO_SINK@.monitor | --no-audio]
```

De la primera, cinco flags no son lo que parecen:

- **`-b 0` NO es el bitrate.** En wf-recorder 0.6.0 la opción corta `-b` es
  `--bframes` (el bitrate de toda la vida fue `-B`, y aquí `-B` es
  `--buffrate`). Se pone a 0 porque los codificadores h264 por VAAPI del Intel
  no producen fotogramas B: pedirlos ahí es un error o, peor, un archivo que se ve
  bien y se rompe en el editor. Comprobado: con `-b 0` el `.mp4` sale con
  `has_b_frames=0` y se abre sin quejarse.
- **No se pasa `-d`.** wf-recorder detecta solo que el codificador es el mismo
  dispositivo que el del compositor y activa por su cuenta la captura dmabuf
  (cero copia) y el filtro `scale_vaapi=format=nv12:out_range=full`
  (`main.cpp:1267` y `1282`). Decírselo a mano solo serviría para fastidiar.
  Comprobado: sin `-d` avisa `enabled DMA-BUF capture, device
  /dev/dri/renderD129` y mete él solo el filtro.
- **`-o` es obligatorio en cuanto hay más de un monitor**: sin él wf-recorder
  abre un **menú interactivo** para preguntar cuál (`choose_interactive()`,
  `main.cpp:1347`), que en una shell sin terminal se queda esperando un teclado
  que nunca llega. El nombre sale de `niri msg -j focused-output`, y se saca del
  primer `"name"` porque ese comando devuelve UN output, no la lista.
- **La `-a` lleva el monitor del altavoz PEGADO, sin espacio:
  `-a@DEFAULT_AUDIO_SINK@.monitor`.** Sin dispositivo, wf-recorder abre el
  **origen** por defecto de Pulse —el micrófono—, no el audio del sistema, y no lo
  dice por ninguna parte: la pista aac se crea igual de contenta. Medido aquí, con
  el micro **muteado** y música sonando: `-a` a secas deja la pista **en silencio**
  (RMS 0) y `-a@DEFAULT_AUDIO_SINK@.monitor` mete la música (RMS 2338, con el
  altavoz en 1916). Y al revés, con el altavoz callado y el micro con voz: la pista
  sale en silencio (RMS 0) con el micro en 1212. O sea que se grababa **al revés**
  de lo que prometen los dos ajustes: la voz con el micro apagado y el audio del
  sistema nunca, y con el micro puesto las dos pistas del `.mp4` eran **el mismo
  micrófono** (envelope de la primera contra el micro 0.94 y contra el altavoz
  0.44; la segunda, 0.89 contra el micro).
  El `@DEFAULT_AUDIO_SINK@.monitor` lo resuelve WirePlumber al abrir el
  dispositivo, así que no hace falta saber el nombre de la tarjeta —que además
  cambia de máquina— ni el idioma con el que la describe. También funciona la
  descripción exacta del monitor (`Audio Interno Estéreo analógico.monitor`), y esa
  sí depende de las dos cosas.
- **`--audio-backend` va con la `-a`, y el backend es `pulse`.** El segundo solo
  *elige* por dónde se captura: sin `-a` wf-recorder no abre ningún stream
  de audio y el `.mp4` sale con una pista y sin la otra, sin decir nada. Y el
  backend nativo de PipeWire —lo obvio— **no funciona aquí**, ni con el
  dispositivo nombrado: abre el stream, crea la pista aac y no le llega ni un
  buffer, así que el vídeo sale **mudo** con el mismo código de salida 0 y el log
  finishes en `Qavg: nan` (el de
  PulseAudio pone `Using PulseAudio device: default` y un `Qavg` de verdad). El
  de PulseAudio, que aquí habla con PipeWire por `pipewire-pulse`, sí mete la
  pista. Como el fallo es **mudo** no se puede detectar en ejecución, así que lo
  de serie es lo que se ha medido, y queda en `recordAudioBackend` por si en otra
  máquina el nativo es el bueno. (`rec backend pulse|pipewire` por IPC.)

  > Ojo con un valor inventado: `AudioReader::create` solo reconoce `pulse` y
  > `pipewire` (`audio.cpp:15` y `24`); cualquier otra cosa devuelve `nullptr` y
  > se graba sin audio **sin avisar**. `Record.audioBackend` acota el ajuste a
  > los dos, y el IPC rechaza lo que no sea uno de ellos.

### Parar es una señal, no un `running = false`

`Process.running = false` en Quickshell manda SIGTERM y luego SIGKILL sin
esperar, y un `.mp4` al que le matan el proceso a bruto no tiene cabecera: es
inservible. Así que parar es `recProc.signal(2)` (SIGINT), que wf-recorder trata
como parada **graciosa** y remata el fichero (`GRACEFUL_TERMINATION_SIGNALS` =
SIGTERM/SIGINT/SIGHUP, `main.cpp:39`). El `running = false` queda como red, en
un `Timer` de 3 s por si el proceso se negara a morir. `niri-window-rec` recoge las
dos señales igual de bien —con un **self-pipe** en el bucle de PipeWire, ver «Grabar
una ventana»— y remata su `.mp4` cerrando el `stdin` de ffmpeg y esperándolo.

**Pausar es cerrar el trozo y abrir otro**, y se sustituyó a un SIGSTOP/SIGCONT
que ya no está en el código. La razón está medida. Al congelar el proceso con
SIGSTOP lo que se congela es el **consumidor**, no las fuentes: la captura sigue
llegando, el buffer se llena, y lo que sale son unos segundos de **vídeo
congelado y mudo** en medio del fichero. No era un hueco, que se habría notado
al instante, sino material de más: 4 s grabados + 12 s en pausa daban un vídeo de
15,88 s mientras el reloj decía 00:04, y la pista de audio sí que medía 4,29 s.
El vídeo mentía, y era justo lo que el usuario veía: el vídeo no cuadraba
con el reloj.

Así que `_commitSegment()` guarda el trozo recién cerrado y `resume()` arranca
otro con `_startSegment()`. Esto obliga a tener en cuenta cosas que están en el
código por eso:

- **El primer trozo va directo a `currentFile`**, que es donde acaba el vídeo. El
  caso normal —grabar sin pausar nunca— no paga nada: sin concat, sin copia y sin
  renombrar. El pegado solo se paga a partir del **segundo** trozo.
- **Los trozos siguientes van a `.rec-<sello>-<n>.mp4` en la MISMA carpeta**, y no
  a `/tmp`: los temporales están en tmpfs, o sea RAM, y un vídeo de varios GB se
  comía la memoria del equipo. En la misma carpeta el `mv` final es atómico (mismo
  sistema de ficheros) y no copia nada.
- **El último trozo también se recoge**, en la rama de parada y no en la de
  pausa. Recogerlo solo en la de pausa perdía justo el trozo con el que se paró,
  que era el final entero de la grabación.
- **Nunca se recodifica nada**: el pegado es el demuxer concat de ffmpeg, que solo
  mueve paquetes. Un vídeo de 2 GB se une en segundos.
- **`_joining` bloquea Grabar, Descartar y `dismiss()`** mientras ffmpeg escribe.
  Sin eso, arrancar otra grabación en ese momento pisaría el `currentFile` y los
  temporales que ffmpeg está leyendo, y saldría un vídeo con trozos de dos
  grabaciones distintas.

Mientras pega, la burbuja dice **«Uniendo»** y `state()` añade `uniendo=1` y
`trozos=N`; no es decorativo, es lo que distingue «todavía guardando» de
«guardado». Si el pegado falla, el primer trozo se conserva en su sitio —algo
grabado es mejor que un error a secas— y el mensaje **incluye el stderr de
ffmpeg**, porque si no el usuario solo lee «no se pudieron unir» y no tiene nada
que arreglar.

La lista de concat se escribe en **base64** por `sh -c` + `base64 -d`, el mismo
truco que `Settings.save()` y por lo mismo: son rutas de usuario, con acentos y
espacios, y una comilla de más rompe la línea del `file '...'`.

> **Un aviso conocido que no es un fallo**: al decodificar algunos vídeos con
> pauses, ffmpeg escupe `Application provided invalid, non monotonically
> increasing dts to muxer in stream 0: 172 >= 172`. Es **un fotograma duplicado
> en la costura** entre dos trozos, 1/60 s, y solo del vídeo. El origen está
> medido: el demuxer concat saca el desplazamiento de cada fichero de la duración
> del contenedor, y esa duración puede caer un fotograma por debajo de la largura
> real del vídeo, de modo que el primer fotograma del trozo siguiente aterriza
> encima del último del anterior. Los DTS de los paquetes son estrictamente
> crecientes; el choque solo aparece al reescalar a la base de tiempos del
> mux. Se probó todo lo que se puede probar sin recodificar: `-fflags +genpts`,
> `-avoid_negative_ts make_zero`, las dos juntas, `-fflags +igndts`, `-copyts`,
> `-start_at_zero`, `-muxdelay 0 -muxpreload 0`, `-video_track_timescale` y las
> directivas `duration` de la lista de concat (tanto la del contenedor como la
> real, que es el número de fotogramas entre los fps), sobre 72 permutaciones de
> trozos reales. Nada lo quita. Lo único que lo arregla es
> `-af aresample=async=1 -c:a aac`, que **recodifica el audio entero** de un
> fichero que puede pesar varios GB, y eso contradice el objetivo de no recodificar
> nunca. Se acepta, y además se documenta: el fichero decodifica con salida 0, las
> duraciones son correctas, y lo único que sobra es 1/60 s de imagen repetida en
> el punto exacto donde el usuario pausó y reanudó. Para que no se vuelva a
> mirar como un fallo de la shell.

### El micrófono va aparte, y por eso el pegado son dos pasos

`wf-recorder` 0.6 solo sabe grabar **un** origen de audio: su `-a` lleva un origen
opcional —el que se le nombre, que si no es el micrófono— y no hay segundo stream
(medido en `wf-recorder --help`). Ese origen nombrado es el **monitor del
altavoz**, o sea el audio del sistema, y por eso el micrófono no cabe en su `-a` y se
captura en paralelo, con un ffmpeg al origen por
defecto de Pulse:

```
ffmpeg -v error -y -f pulse -i default -c:a aac -b:a 192k .rec-<sello>-mic-<n>.m4a
```

`-f pulse` y no el backend del ajuste: ese (`recordAudioBackend`) solo le vale a
wf-recorder, que habla con PipeWire por su propia API. Aquí el protocolo de
PulseAudio es el que hace falta, y `pipewire-pulse` lo habla igual que el de toda
la vida. Se para con **SIGINT en paralelo** a wf-recorder, no cuando este avise:
cerrarlo después haría que cada trozo de audio acabara un poco más largo que su
trozo de imagen, y el retraso se sumaría de pausa en pausa. Como con el vídeo, a
lo bruto el `.m4a` no tiene cabecera y ffprobe no lo lee (medido: el mismo
comando con `kill` en vez de `SIGINT`).

De ahí salen tres decisiones, y las tres por lo mismo, porque si no el audio miente:

- **Un archivo por trozo de vídeo, no uno para toda la grabación.** Si un único
  audio atravesara las pausas, al pegarse se iría retrasando respecto a la imagen
  justo en los trozos que importan. Con un archivo por trozo el pegado es 1:1.
- **Dos pasos encadenados**, con `_step` diciendo cuál toca: primero se unen los
  trozos de vídeo a `.rec-<sello>-join.mp4` y se mueve encima de `currentFile`, y
  después se mete el audio:
  `ffmpeg -i currentFile -f concat -i <lista del micro> -map 0:v -map 0:a? -map 1:a
  -c copy .rec-<sello>-mux.mp4`. El demuxer concat como **segunda entrada** es lo
  que junta los trozos de micrófono, así que no hace falta un temporal intermedio
  ni un pegado aparte. `-c copy` porque los dos audios son aac y en un mp4 caben
  los dos sin tocar un paquete, y `-map 0:a?` con interrogante porque con el audio
  del sistema apagado ese mapa no tiene a qué apuntar y sin el interrogante ffmpeg
  aborta (medido).
- **La decisión del pegado la cede el micrófono, no wf-recorder.** ffmpeg tarda un
  par de cientos de ms en rematar el `.m4a` después del SIGINT, así que cuando
  wf-recorder avisa el micro sigue vivo; decidir ahí sería mirar la lista a medias
  y el micrófono se perdería siempre. `_onExited` deja la decisión pendiente
  (`_micWait`) y la toma el `onExited` del micro.

**El interruptor del micrófono manda sobre la CAPTURA, no solo sobre el ajuste.**
Es la misma regla que las caras del pill —**lo que se enciende es lo que se ha
pedido**—, y aquí se nota justo a mitad de una grabación: `setMic()` apaga el
ffmpeg en el acto si se le quita y lo arranca si se le pone, sin tocar el fichero
de vídeo que se está escribiendo. Antes solo escribía el ajuste, y el resultado
era un interruptor apagado con la voz todavía escribiéndose en un `.m4a` que iba
a acabar en la basura (medido: `rec mic 0` con la grabación en marcha apagaba el
glifo y el proceso `ffmpeg -f pulse` seguía ahí, hasta el final). Van los dos por
ese mismo sitio, el glifo del panel y el verbo `rec mic` del IPC, que antes
escribía el ajuste por su cuenta y por eso se desligaba de la captura.

Que se pueda apagar no quiere decir que se pueda pegar: **lo que acabe en el
fichero lo decide el final, y solo con el micrófono puesto de principio a fin.**
Si se quitó a medias y se quedó así, el fichero sale sin voz y sin decir nada,
que es lo pedido. Si se quitó y se volvió a poner, los trozos de micrófono no
llegan a ser uno por trozo de vídeo, el pegado se rechaza y el aviso sale con
«Sin micrófono: el micrófono no grabó todos los trozos» (medido: dos archivos
`-mic-0` y `-mic-1` para un solo trozo de vídeo, y el `.mp4` con una pista de
audio). Es lo único honesto: media pista de voz va corrida respecto a la imagen a
partir del momento en que se apagó, y eso es peor que no tener voz. Por eso el
micro lleva **contador de archivo propio** (`_micSegN`) y no el del trozo de vídeo:
al volver a encenderlo dentro de un mismo trozo necesita un archivo nuevo, y con
`-y` machacaría el audio ya grabado de ese trozo.

**El código de salida del ffmpeg del micro no se mira**, porque medido aquí no
dice si el archivo vale: el mismo comando rematado con SIGINT —que sí deja un
`.m4a` que ffprobe lee— sale con **255**, una fuente de Pulse que no existe sale
con **0** sin dejar archivo, y un error de verdad sale con **254**. El que juzga
el archivo es el pegado: si un `.m4a` sale vacío o roto, el demuxer concat falla
ahí y se avisa con lo que diga ffmpeg, que es justo el mensaje útil. Y como el
vídeo está bien en ese caso, **no es un «no se pudo grabar»**: se guarda igual y
el aviso añade una línea «Sin micrófono: …» con el motivo, incluido lo que
escribió el ffmpeg del micro, que es donde está la causa cuando la fuente no se
puede abrir.

> `SplitParser` entrega **una línea por `onRead` y nunca devuelve el delimitador**
> (documentado en `Screenshot._winLines`), así que los cuatro buffers de stderr de
> `Record.qml` devuelven el `\n` a mano. Sin eso `_shortError` —que saca la última
> línea separando por `\n`— devolvía el párrafo entero pegado como si fuera una
> línea, y el aviso del final era un muro de texto. Y esos errores se limpian en
> `_begin()`, porque si el pegado anterior falló y este no, el aviso acababa
> contando lo de aquella, con un fichero que ya ni existía.

### La región va con dmabuf, sin reintento, y es una decisión medida

El `-g` de wf-recorder toma geometría **GLOBAL** (`main.cpp:1039-1040` le resta
el x/y del output), que es lo que el overlay ya tenía: `selRect` es local al
output y se le suma `regionOffsetX/Y` antes de llamar. Ancho y alto se redondean
a **pares** porque h264 va en croma 4:2:0: con un lado impar el borde queda a medio
píxel. Que wf-recorder lo admita no es excusa —comprobado: un `-g "0,0 101x101"`
graba y devuelve un `.mp4` de 101×101, con el relleno del codificador por
dentro—, pero `_geomStr` redondea **abajo** a propósito, y perder el último píxel de
un borde se nota menos que grabarlo de más. Comprobado: `-g "100,50 800x600"` da un
`.mp4` de 800×600 clavados.

Y cada lado tiene un **suelo**, el del codificador: por debajo de **18 px** el
`h264_vaapi` no abre el grafo y wf-recorder se va con el **255 sin dejar fichero**.
Comprobado en esta máquina: `16x16`, `16x24`, `24x16`, `32x16`, `16x64` y `2x512`
fallan —*«Failed to configure graph filter: Invalid argument»* o *«avcodec_open2
failed: Invalid argument»*—, y `18x18`, `22x22`, `400x18`, `874x40` y `200x60` graban
bien. El suelo se comprueba en `startRegion` (`_minSide`) **antes** de lanzar nada:
con una ventana o una zona más pequeña el panel avisa *«esa ventana es demasiado
pequeña: mínimo 18x18»* y se vuelve a abrir, que es lo mismo que hace cancelar la
elección con Escape. Lo que no se hace es ampliar lo elegido hasta el suelo para
tener algo que grabar: el vídeo saldría de un encuadre que no es el que se eligió.

**No hay reintento con `--no-dmabuf`**, y quitado está a conciencia, después de
medir las dos ramas. Las dos van al revés de lo que suponía el diseño:

| rama                                        | resultado medido                                  |
| ------------------------------------------- | ------------------------------------------------- |
| región con dmabuf (la de ahora)             | **funciona**: 800×600 exactos, salida 0, con audio |
| `--no-dmabuf` (el supuesto plan B)          | **rota**: salida 255 y **ningún fichero**          |

Lo de la primera fila es que niri no es wlroots, así que el aviso que suelta el
propio wf-recorder («puede no funcionar con wlroots antiguos»,
`main.cpp:1278`) no va con él. Y lo de la segunda es que `--no-dmabuf` combinado
con `-c h264_vaapi` está **roto**: sin dmabuf wf-recorder mete `hwupload,`
delante de su filtro (`main.cpp:1282`), ese `hwupload` no recibe el dispositivo
y el grafo ni siquiera se monta — *«A hardware device reference is required to
upload frames to»*.

O sea que el plan B no era un plan B: convertía una captura que podía funcionar
en un fallo seguro, y de paso perdía el fichero del primer intento. Si algún día
la región con dmabuf falla de verdad, lo que sale es el error de wf-recorder en el
panel —que es la verdad—, y arreglarlo es cosa de esa versión, no un `if` más
aquí.

> **La región se ha visto fallar de forma intermitente, y conviene saber cómo.**
> En una tanda de pruebas `wf-recorder` se estrelló al rematar y dejó el `.mp4` con
> 48 bytes, que es solo la cabecera `ftyp` y **cero fotogramas**: ni imagen ni
> audio. Lo que se midió es que **no depende de dónde esté la región** —se probó
> un mapa 2D completo, con y sin daño en pantalla, con y sin audio, y a 24, 30, 60
> y 144 fps— sino de **cuándo**: todo lo grabó bien en 28 pruebas seguidas, y
> antes falló en silencio un rato entero. Es decir, un fallo transitorio de la
> captura con dmabuf, no un límite de la región.
>
> No se disfraza en el shell, y la razón es que la verdad ya sale sola: Quickshell
> reporta la muerte por señal como el número de la señal, así que un SEGV llega
> como código 11 y `_exitPhrase` lo nombra («wf-recorder se estrelló») en vez de
> tragárselo. Lo que **no** se hace es reintentar a ciegas, porque un reintento
> que vuelve a fallar deja dos ficheros a medias y no arregla la causa; y lo que
> tampoco se hace es dar el visto bueno, porque `_settle(false, …)` no llega a
> «Grabación guardada» sin un código 0.

El overlay es el **de las capturas**, con `Screenshot.target = "rec"`, y no una
copia: el arrastre, el picker de ventanas con su resaltado en vivo y el margen
para que el overlay salga del fotograma ya estaban escritos y probados. En modo
grabador se oculta la tarjeta inferior (el modo ya venía elegido en el panel) y
`setMode()` no hace nada, que si no el `1`/`2`/`3` del teclado del overlay
cambiaría a «ventana» lo que el panel pidió como «región». Escape en rec vuelve al
**panel del grabador** en el mismo fotograma (`Screenshot.close()` ramifica), y no
al menú de captura.

> **El rectángulo de la ventana elegida se copia número a número, no como
> `rect`.** Al elegir ventana en el grabador, `clickPick()` congela el rectángulo
> global en `_pickRect` y 250 ms después lo entrega `pickLaunch` a
> `Record.startWindow()`. Los internos se limpian justo antes de llamar (para que el
> script de captura no lea un `-1`), pero el rectángulo se copiaba con
> `var r = root._pickRect`, y en QML un `rect` es un **tipo de valor compartido, no
> copiado**: puesto `_pickRect` a `Qt.rect(0,0,0,0)`, `r` pasaba también a
> `0,0 0x0` —comprobado—.
>
> O sea que el grabador se llevaba **siempre** un 0x0, `_geomStr` lo convertía en
> «0,0 2x2» y wf-recorder moría con el 255 y su error de grafo sin dejar fichero:
> el mismo error críptico del suelo de 18 px, y por un motivo del todo distinto
> (esto no tenía nada que ver con el tamaño de la ventana). En la ruta de captura
> no se notaba, porque el script no usa el rectángulo sino el id de niri y es niri
> quien pregunta la geometría.
>
> Ahora se leen los cuatro números (`_pickRect.x`, `.y`, `.width`, `.height`), que
> sí se copian. Comprobado con la ventana de Chrome, que entonces ocupaba
> `965,58 945x1012`: `-g 965,58 944x1012` (el 945 se queda en 944 por el
> redondeo a pares) y un `.mp4` de **944×1012** con audio.

### Grabar una ventana: la captura la hace niri, y la sigue

Por la vía de `wf-recorder` no hay nada que hacer: solo conoce `-o` (la pantalla
entera) y `-g "x,y WxH"` (un rectángulo) —comprobado en su `--help`— y **un
rectángulo se queda quieto mientras graba**. Lo que sale en el vídeo es lo que haya
en esos píxeles en cada instante, así que si mueves el foco a otra ventana, si la
vista se desplaza, si redimensionas la elegida o si te vas a otro escritorio, lo
que hay dentro del área cambia y la ventana se va de ahí.

Es justo lo que distingue este modo del de capturas: allí sí se puede ir «por
ventana» porque el trabajo lo hace niri entero, con `screenshot-window --id` y su
propio compositor. Pero eso es **una foto**, y `wf-recorder` solo sabe hacer
rectángulos. Para el vídeo continuo hay otra puerta —la de niri—, y el modo ventana
la usa: **niri captura la ventana y la sigue**, así que moverla, cambiar de
escritorio o redimensionarla ya no rompe nada. El reparto queda así:

| modo        | quién captura                              | sigue a la ventana |
| ----------- | ------------------------------------------ | ------------------ |
| pantalla    | `wf-recorder -o`                           | —                  |
| región      | `wf-recorder -g`                           | no                 |
| **ventana** | **niri, por screencast** (`niri-window-rec`) | **sí**           |

Y como la captura ya no es un rectángulo congelado, los dos avisos que este modo
tenía —«la ventana no está donde se eligió» y «no cabe en la pantalla»— **dejan de
tener sentido** en él: están explicados más abajo, con lo que les pasa ahora.

Del vídeo continuo de una ventana hay que hablar aparte, porque es un sitio donde
la respuesta fácil es falsa:

> **Ojo con lo que sigue.** Se escribe a menudo que niri no puede emitir vídeo de una
> ventana porque «solo publica `CreateSession`». Es **falso**, y el error es de
> mapa: `org.gnome.Mutter.ScreenCast`
> tiene la sesión en la raíz y **los métodos en el objeto de sesión**, que es lo que
> devuelve `CreateSession`. Ahí están, medido en niri 26.04:
>
> ```
> $ gdbus introspect --session --dest org.gnome.Mutter.ScreenCast \
>     --object-path /org/gnome/Mutter/ScreenCast/Session/u90
>   interface org.gnome.Mutter.ScreenCast.Session {
>     methods:  Start();  Stop();
>               RecordMonitor(in s connector, in a{sv} properties, out o);
>               RecordWindow(in a{sv} properties, out o);
>     signals:  Closed();
>   }
> ```
>
> `RecordWindow` con `{"window-id": <uint64>}` (con el id de `niri msg --json
> windows`; un diccionario vacío contesta `missing field 'window-id'`) devuelve un
> objeto de stream, y al `Start` de la sesión salta `PipeWireStreamAdded(u node_id)`
> con un nodo de PipeWire real: `pw-cli info 88` da `media.name =
> "niri-screen-cast-src"` y `media.class = "Stream/Output/Video"`. Es decir que **sí
> hay vídeo continuo de una ventana, y niri es quien la sigue** (de ahí
> `niri msg action set-dynamic-cast-window`, que además cambia el objetivo en
> caliente).
>
> **Dos detalles de la señal que cuestan una tarde cada uno.** (1)
> `PipeWireStreamAdded` es una señal del **objeto de STREAM**, no de la sesión, así
> que hay que suscribirse con el `object-path` del stream que devolvió
> `RecordWindow`; escuchando la sesión no llega nunca y el fallo se ve como un
> timeout sin mensaje. (2) El `GMainLoop` de la espera tiene que existir **antes** de
> suscribirse y del `Start`: la señal puede entregarse durante el propio `Start`, y
> con el bucle creado después esa entrega se pierde y se esperan 10 s por algo que ya
> había llegado.
>
> **Con una ventana que ya no está, niri no falla: cierra la sesión.** Un
> `RecordWindow` con un id inventado contesta un stream igual de contento, y el error
> de verdad llega como la señal `Closed()` de la sesión, que se emite en el acto. Se
> escucha, y así el panel dice *«esa ventana ya no está abierta»* al instante en vez
> de esperar al timeout. Importa porque entre el clic del selector y el arranque la
> ventana se puede cerrar, y ese es un caso real.
>
> **Se usa, y el cliente es `scripts/niri-window-rec`** (C, en el repo, compilado con
> `make -C scripts`). Enlaza el nodo, importa los dmabuf de la ventana, la sigue
> cuando se mueve, cambia de escritorio o se redimensiona, y entrega los fotogramas
> a `ffmpeg`, que codifica con `h264_vaapi` en la misma GPU que dibuja. Las piezas
> que había que resolver están todas medidas, y son estas:
>
> - **GStreamer no lo puede abrir** (sigue siendo cierto, y es lo que motivó
>   escribir el cliente): `pipewiresrc` acaba siempre en `stream error:
>   target not found`, y da igual cómo se le diga: el id local del nodo, su serial
>   global (`object.serial`), el nombre del nodo, el nombre del medio, y también
>   sin `target-object` (que lo deja elegir solo, y no encuentra ninguna fuente de
>   vídeo). El nodo no falta: `pw-cli info` lo ve, con sus puertos y su estado. Así
>   que lo que falla es cómo busca GStreamer su destino —el código de
>   `gstpipewiresrc` no se ha podido leer en esta máquina, así que la causa exacta
>   queda sin comprobar—, no que el stream no exista.
> - **El import del dmabuf tiene dos trampas, y las dos están medidas.** (1) niri
>   ofrece una lista de modificadores DRM y aquí (i915/iris) el que elige es
>   Y-tiled **con CCS**, o sea comprimido sin pérdida: un buffer así no se puede
>   samplear (`eglCreateImageKHR` → `EGL_BAD_MATCH`) ni leer como Y plano. Fijando
>   el modificador a **LINEAR (0)** en el `SPA_PARAM_Format` se resuelve —niri lo
>   anota como `find_preferred_modifier: modifiers=[0]`—. (2) El device de EGL hay
>   que elegirlo **probando**: `drmGetVersion` no funciona sobre el fd de un
>   dma-buf, así que no se puede preguntar de qué GPU vino, y con dos tarjetas el
>   device por defecto (la NVIDIA, `renderD128`) devuelve una imagen que luego no
>   se puede ni montar en un FBO. Importando de verdad y leyendo un píxel se
>   distingue el bueno (`renderD129`, iris) del malo.
> - **Y hay que publicar `EnumFormat`, no solo `Format`.** Al redimensionar la
>   ventana niri manda un `ParamFormat` nuevo, el enlace vuelve a negociar, y
>   negociar necesita que el consumidor diga qué formatos acepta: con solo el
>   `Format` fixado el enlace falla con `no more input formats` y se muere en el
>   primer resize. El tamaño va como rango completo (`0..0x7fffffff`) porque un
>   tamaño fixado nunca casaría con el nuevo.
> - **El id del nodo va en el `target_id` del enlace, no en una propiedad.** Este fue
>   el fallo más caro: ponerlo en `PW_KEY_TARGET_OBJECT` deja el enlace **sin
>   formato** —el stream se queda «paused», sin puertos—, porque esa clave la compara
>   WirePlumber contra `object.serial`, que **no** es el id local del nodo (lo prueba
>   `/usr/share/wireplumber/scripts/linking/find-defined-target.lua`: `target.object`
>   ↔ `object.serial`, `node.target` ↔ `node.id`). El id va como argumento
>   `target_id` de `pw_stream_connect`. El síntoma era un enlace vacío con «no more
>   input formats», que apunta a otro sitio por completo.
> - **El canal es B,G,R,X.** Lo que niri entrega es `BGRx` (spa_fmt 8), que en
>   `ffmpeg` es **`-pix_fmt bgr0`**: ni `bgra` (que intercambia el rojo y el azul) ni
>   `rgb0` (que los deja al revés). Comparado el fotograma grabado con un
>   `niri msg action screenshot-window` de la misma ventana: **0 píxeles distintos**
>   con `bgr0`, y de por medio con los otros dos.
> - **Los fotogramas de niri van por daño, no por reloj.** Un nodo de screencast solo
>   entrega fotograma cuando la ventana cambia: con la ventana quieta se midió **1
>   fotograma en 12 s**, y un `.mp4` así no es un vídeo de 60 fps, es un puñado de
>   imágenes. Por eso el binario tiene un **temporizador en el bucle de PipeWire** que
>   reemite el último fotograma al ritmo pedido. Medido: ventana animada → 270
>   fotogramas en 9 s (30 fps exactos), ventana quieta → 239 en 8 s.
> - **Y el apagado, que costó lo suyo.** `pw_loop_add_signal` dejaba el proceso
>   colgado una de cada tres veces al parar. El SIGINT/SIGTERM se recoge ahora con un
>   **self-pipe** (`pw_loop_add_io`): el manejador escribe un byte y el bucle lo lee y
>   termina. Medido: 3 de 3 arranques/redimensionados/SIGINT limpios. También se
>   ignora `SIGPIPE`, para que un `ffmpeg` muerto devuelva `EPIPE` en el `write` —y el
>   binario termine avisando— en vez de matarlo por la señal.
>
> El resultado es correcto: la salida coincide **píxel a píxel** con un
> `niri msg action screenshot-window` de la misma ventana (0 píxeles distintos con
> `magick compare -metric AE`). Y comprobado de punta a punta desde la shell: ventana
> animada a 60 fps, `.mp4` con vídeo **y** audio, dos trozos pegados tras una pausa y
> el error de una ventana cerrada dicho al instante.
>
> **Lo que cuesta: el lienzo se fija al primer tamaño.** Cuando la ventana se
> redimensiona a mitad de grabación, niri cambia el tamaño del stream y hay que
> decidir qué hacer con los fotogramas de otro tamaño. Aquí se **fija el lienzo al
> tamaño del primer fotograma** y a partir de ahí se recorta (si la ventana crece) o
> se rellena de negro (si encoge). Es gratis y el `.mp4` siempre es válido, al revés
> que reescalar, que obligaría a recodificar. Medido: 945×1014 → 700×1014 → 700×500
> conserva el lienzo y no rompe nada. Si redimensionas **durante una pausa**, el trozo
> siguiente nace con su propio lienzo y el pegado falla (el demuxer `concat` no mezcla
> tamaños): se avisa con lo que diga ffmpeg, igual que con el micrófono.
>
> **El audio del sistema lo mete el propio binario** (`-f pulse -i
> @DEFAULT_AUDIO_SINK@.monitor` en su mismo `ffmpeg`, con `-shortest`), que es la vía
> que ya usaba `wf-recorder -a` y así el `.mp4` del trozo sale con sus dos pistas de
> una vez. El **micrófono no**: sigue por su ffmpeg aparte y se pega al final, sin
> cambiar ni una línea (ver «El micrófono va aparte»). Y el binario **calla salvo que
> algo vaya mal**: por stderr solo sale el error, con un `grabador: ` delante que la
> shell le quita al enseñarlo (el panel ya dice que es la grabación). Con `--verbose`
> cuenta lo que va haciendo: formato negociado, nodo, fotogramas entregados y
> descartados.
>
> ### La otra puerta, la del portal, y por qué no se toma
>
> Lo de arriba cierra **la puerta de niri por D-Bus**, que es la que da el nodo
> suelto. No cierra todas: niri tiene además la puerta estándar, la del portal de
> escritorio, y lo dice en su propia documentación (`docs/wiki/Screencasting.md`):
>
> > The primary screencasting interface that niri offers is through portals and
> > pipewire. It is supported by OBS, Firefox, Chromium, Electron, Telegram, and
> > other apps. You can screencast both monitors and individual windows. In order
> > to use it, you need a working D-Bus session, pipewire,
> > `xdg-desktop-portal-gnome`, and running niri as a session.
>
> Es la misma vía que usan OBS y los navegadores. **Faltaba un paquete**, y está en
> el árbol: `extra/xdg-desktop-portal-gnome` 50.0-1. Sin él el portal no exponía la
> interfaz: el demonio `org.freedesktop.portal.Desktop` sí estaba corriendo, con el
> backend de gtk cargado, pero al introspectar `/org/freedesktop/portal/desktop` no
> aparecía `org.freedesktop.portal.ScreenCast` entre las interfaces. Los backends
> instalados eran `cosmic`, `gnome-keyring`, `gtk` y `kwallet`; el de cosmic trae
> `ScreenCast` y `Screenshot`, pero declara `UseIn=COSMIC`, así que con
> `XDG_CURRENT_DESKTOP=niri` no se carga, y el de gtk no declara ninguna de las dos.
> **Instalado**, el portal expone `ScreenCast` (`AvailableSourceTypes = 7`: pantalla y
> ventana, `version = 5`). Eso fue lo que arregló **compartir pantalla en Discord**,
> que es por donde entró este hilo, y no tiene nada que ver con el grabador de la
> shell.
>
> **La configuración también está hecha**, y la trajo el propio niri
> (`pacman -Ql niri`): `/usr/share/xdg-desktop-portal/niri-portals.conf`
>
> ```ini
> [preferred]
> default=gnome;gtk;
> org.freedesktop.impl.portal.Access=gtk;
> org.freedesktop.impl.portal.Notification=gtk;
> org.freedesktop.impl.portal.Secret=gnome-keyring;
> ```
>
> que se copiaría a `~/.config/xdg-desktop-portal/portals.conf` (ahí no hay
> ninguno). El formato es el grupo `[preferred]` con las claves `default=` y
> `org.freedesktop.impl.portal.*`, y el ejemplo del propio manual de
> `portals.conf` es justo `org.freedesktop.impl.portal.ScreenCast=gnome`.
>
> **Por qué esa puerta no se toma para el grabador** (para el vídeo de una ventana ya
> está resuelta con el cliente nativo, y así se conserva el selector de aquí): el
> portal no devuelve el nodo, devuelve un **descriptor de fichero de PipeWire**, y
> `pipewiresrc` ese sí lo acepta (propiedad `fd=`), así que además de instalarlo
> habría que pasarle ese descriptor desde otro proceso, que no está comprobado. La
> tubería se montaría con `gst-plugins-good` 1.28.7-2 (también en el árbol, con
> `x264enc` y `mp4mux`); `pipewiresrc` ya está instalado.
>
> **Lo que costaría, sin adornos:** (1) la ventana se elige en el diálogo del portal,
> no en el selector de esta shell —y con ese diálogo se pierden el encuadre en vivo y
> el resaltado de la ventana bajo el cursor—; (2) el punto anterior; (3) el audio se
> rehace, porque el de ahora lo saca `wf-recorder`.
>
> **Decisión: para el grabador no se toma.** El vídeo continuo de una ventana lo da
> el cliente nativo de la puerta de D-Bus, que es la que deja elegir en el selector
> de aquí, y el portal se queda para lo que sí lo necesita: Discord y las demás
> aplicaciones.
>
> ### Los dotfiles de iNiR: se miraron y no resuelven esto
>
> Se miraron porque su grabador es parecido a este (Quickshell, niri, el mismo
> pill).
> Graban con `wf-recorder` como aquí, y su propia wiki lo dice: *«Screen
> Recording — Requires wf-recorder: Region recording uses wf-recorder»*. Su panel
> ofrece «Region» y «Screen», y la región la elige `slurp`. No hay captura de
> ventana.
>
> Lo que sí aportan es el nombre del paquete que faltaba, porque va en su lista de
> dependencias como *«GNOME portal (screenshare)»*, y una idea para el grabador del
> área: su `scripts/videos/record.sh` le pasa a `wf-recorder` el códec por
> hardware (`-c h264_vaapi`, `h264_nvenc` o `libx264`, con `-p b=…` y
> `-F scale_vaapi=…`) y mezcla el audio con un módulo de PipeWire. Eso es calidad
> y consumo de CPU, no ventanas: no cambia lo que se graba, así que no se ha
> tocado nada por su causa.
>
> (Un detalle suyo que sí se miró por si acaso: avisan de que niri siempre mete la
> captura en el portapapeles aunque le pases `--path`. Aquí no es un problema,
> porque `screenshot-window-id.sh` copia el PNG al portapapeles a propósito justo
> después, para el aviso con la vista previa.)

> **El aviso de «se ha movido» ya no se usa, y la vigilancia tampoco.** Con la
> captura en manos de niri la ventana se puede mover, cambiar de escritorio o
> redimensionar sin que el vídeo se entere, así que avisar de que «el vídeo sigue
> grabando el área donde estaba» sería **mentira**: ese aviso describía al
> `wf-recorder` de antes. Por eso `Screenshot.pickLaunch()` no arma la vigilancia
> cuando `Record` ha cogido el camino nativo (`Record._native`), y `noteWindowMoved()`
> se planta si se le llama con una grabación nativa en marcha: ni se consulta la
> posición ni salta nada. El polledor (`watchWindow()` / `checkWatched()`) sigue ahí
> para el único caso en que una «ventana» acaba siendo un rectángulo: cuando el
> selector no trae id y `Record` cae a `wf-recorder -g`.
>
> (El aviso se manda **una vez por grabación** y por el servidor de notificaciones de
> la propia shell y no por el panel, porque durante la grabación el panel está
> cerrado: es la misma superficie que ya usa «Grabación guardada», que es donde el
> usuario mira cuando algo pasa. La comparación va con 4 px de margen y solo se hace
> si la lista de ventanas viene poblada: con la lista vacía no se distingue si la
> ventana se fue o si el poll no pudo leer nada de niri, y un aviso falso es peor que
> ninguno. Medido, cuando se usaba: con el layout quieto el rectángulo no se movió
> **ni un píxel en 83 pasadas** del poll (10 s), y al desplazar la vista saltó a la
> primera. Se rearma en `_begin()`, así que una grabación nueva vuelve a avisar.)

> Trampa de recursión, escrita aquí porque no es evidente: `Record.openMenu()` y
> `Record.openOptions()` llaman a `Screenshot.resetRec()`, **nunca** a
> `Screenshot.close()` — en modo rec `close()` devuelve el panel del grabador, y
> llamarla desde el grabador se llamaría a sí mismo sin fin.

### Si la ventana no cabe en la pantalla: se graba la parte que se ve

> Esto es cosa del camino de `wf-recorder`, o sea **la región** y el caso raro en que
> una «ventana» acaba siendo un rectángulo (el selector sin id, ver arriba). Grabar
> una **ventana** con niri no lo necesita: niri captura la ventana entera, quepa o
> no, porque no hay ningún `-g` que acotar. Se deja escrito porque el acotado sigue
> vivo en los otros dos caminos.

Eligiendo una ventana más grande que la pantalla —Chrome ocupa 1900 px de ancho en
un eDP-1 de 1920— el rectángulo congelado se salía por la derecha, y lo que salía
no era ni la ventana ni un error: era **la pantalla entera**. Medido con
wf-recorder 0.6.0 y los mismos flags que usa el grabador, en un eDP-1 de
1920×1080:

| `-g` pedido         | ¿cabe?            | `.mp4` resultante |
|---------------------|-------------------|------------------|
| `100,100 400x300`   | sí                | 400×300          |
| `965,58 955x1012`   | sí, justo         | 955×1012         |
| `100,100 1800x1000` | no, por el alto   | **1920×1080**    |
| `965,58 1900x1012`  | no, por el ancho  | **1920×1080**    |

O sea que no falla ni recorta: **graba otra cosa**. Y lo dice, pero por stderr y en
una línea: `Bad geometry: 965,58, capturing whole output instead.` seguida de
`selected region 0,0 1920x1080`. Ese stderr lo guarda `Record` para enseñarlo en el
panel, y durante la grabación el panel está cerrado, así que el aviso no lo lee
nadie: de ahí el vídeo a pantalla completa sin explicación.

Por eso el rectángulo se acota antes de grabarlo. `Screenshot.clampToOutput()` lo
recorta contra el rectángulo lógico del output donde cae la ventana
(`outputFor()`, con el de más solape si se solapara con varios: es el que más de la
ventana deja a la vista, y el recorte tiene que caber en una pantalla, porque si no
cabe wf-recorder graba esa pantalla entera), y lo hace con los rectángulos de `niri
msg --json outputs`: un **mapa** por conector (`{"eDP-1": {…}}`), no una lista, que es
un detalle que tumba el `parseOutputs` entero (y el aviso con él) si se da por hecho
lo contrario. Se graba la parte de la ventana que se ve —que es lo único grabable— y
se avisa **una vez por grabación**, por el mismo sitio que el aviso de movimiento:
*«La ventana no cabe en la pantalla — Se graba la parte que se ve de ella, no entera.
Si quieres la ventana completa, encógela o ponla en otro sitio»*.

Comprobado con la ventana de Chrome (1900×1012 en `965,58`): `-g 965,58 954x1012`
—el 955 se queda en 954 por el redondeo a pares— y un `.mp4` de **954×1012 con
audio**, donde antes salía uno de 1920×1080. Y con una ventana que sí cabe
(`400x300` en `100,100`): `-g 100,100 400x300`, sin recorte y sin aviso.

Tres detalles que importan:

- **La vigilancia recibe el rectángulo sin acotar.** `watchWindow()` compara la
  ventana de niri con la que se eligió, así que si se le pasara el recorte, toda
  grabación de una ventana que asome un píxel se anunciaría como «movida».
- **Sin los outputs no se acota nada.** `_outRects` lo rellena el mismo poll del
  picker, que solo corre eligiendo o vigilando. No saber dónde está la pantalla es
  motivo para no tocar el rectángulo, no para recortarlo a lo que sea.
- **Lo que no cabe es el panel, no el grabador.** Un recorte por debajo del suelo de
  18 px no se graba: `Record.startRegion()` lo rechaza y explica *«esa ventana se
  sale de la pantalla: solo se ve 10x1012»* (comprobado con una ventana en
  `1910,58` de 1900 de ancho, de la que solo asoman 10 px). «Es demasiado pequeña» a
  secas mandaría a ampliar una ventana que lo que tiene es salirse.

### Dónde caen los vídeos

`recordDir` vacío no significa «una carpeta concreta»: significa **la primera de
estas cuatro que exista**, y el orden está en `Record.dir`, que es una
`readonly property` y se recalcula sola:

1. **El ajuste del usuario**, si lo puso. Gana sobre todo lo demás. Un `~`
   inicial se expande a `$HOME`, para que escribir `~/Vídeos` en el IPC funcione
   sin que nadie tenga que acordarse de la ruta entera.
2. **`XDG_VIDEOS_DIR` del entorno**, si está exportada.
3. **`~/.config/user-dirs.dirs`**, parseado. Este paso no es un detalle, existe
   por un bug real: en esta máquina la variable **sí** está declarada en ese
   fichero (`XDG_VIDEOS_DIR="$HOME/Vídeos"`) pero **no** está exportada al
   entorno —no sale ni del shell ni del entorno del proceso de Quickshell—. Sin el
   paso 3, `dir` llegaba al final, devolvía `~/Videos`, y **creaba una carpeta
   `~/Videos` que el usuario no tiene y no quiere**, en vez de usar su `Vídeos` de
   verdad. Con el paso 3, wf-recorder recibe `-f /home/sedres/Vídeos/…`.
4. **`~/Videos`**, el último recurso.

Solo el paso 3 tiene que leer un fichero de disco, y por eso es el único que no
es código puro: se lee **una vez al arrancar** con un `cat` cuyo `StdioCollector`
rellena `_xdgVideosDir`. Y solo se lanza **si el paso 2 no ha dado nada**, porque
en una sesión que sí exporta la variable sería tirar un proceso a lo tonto en
cada arranque. Es un `cat` y no un `FileView` por lo mismo que `settings.json`: el
texto de un `FileView` es la caché de una lectura asíncrona y puede llegar vacío
o viejo, y un `dir` a medio leer es un `mkdir` donde no toca.

### Dónde caen las capturas

El menú de capturas (Mod+Shift+S) resuelve su carpeta **igual** que el grabador,
pero para IMÁGENES y con su propio ajuste (`screenshotDir`), porque no es la
misma llave: `recordDir` apunta a la carpeta de vídeos y `screenshotDir` a la de
capturas, y lo que se guarda en una no tiene sentido en la otra. El orden, en
`Screenshot.shotDir`:

1. **El ajuste del usuario** (`screenshotDir`), si lo puso, con `~` expandido.
2. **`XDG_PICTURES_DIR` del entorno**, con `/Screenshots` al final.
3. **`~/.config/user-dirs.dirs`**, el `XDG_PICTURES_DIR` de esta máquina (el
   mismo paso 3 que `Record.dir`, por la misma razón: en una instalación en
   español la variable suele vivir solo en ese fichero).
4. **`~/Pictures/Screenshots`**, el último recurso.

Y además de dónde, **si** se copia al portapapeles lo decide `screenshotClip`,
porque capturar para pegar (el uso de siempre, `true`) y capturar para archivar
(que deja el PNG en la carpeta y no toca el portapapeles) son dos salidas que no
se eligen con el mismo gesto. Los tres scripts de captura
(`scripts/screenshot-region/screen/window-id.sh`) reciben la carpeta ya resuelta
y el flag como argumentos finales opcionales: llamarlos a mano con la firma de
siempre sigue funcionando.

### Sin `wf-recorder`, el panel lo dice

`Record.probe()` hace `sh -c "command -v wf-recorder"` una vez al arrancar (y de
nuevo cuando hace falta: el usuario puede instalarlo sin recargar la shell). Si
no está, el panel **no finge**: el botón sale apagado y a su izquierda está el
comando exacto (`sudo pacman -S wf-recorder`). Un botón que no hace nada y
ningún sitio donde decir por qué es la peor forma de fallar.

> Ojo con leer eso como «hace falta `wf-recorder` para todo»: el modo **ventana** no
> lo usa (lo hace `scripts/niri-window-rec`), pero el sondeo se deja como está —un
> solo `command -v`— porque el pegado de los trozos y el micrófono sí son `ffmpeg` y
> porque un `wf-recorder` que falta es un problema de la máquina, no solo del modo.
> Lo que **sí** hay que tener compilado para grabar una ventana es el binario del
> repo: si falta, el proceso ni arranca y el panel lo dice con el error del sistema
> (`make -C scripts` lo construye; sus dependencias están en «La lista completa»).

Cuando algo falla de verdad, el mensaje son **dos cosas**: lo que cuenta el
**código de salida** y, si la hubo, la **última línea de stderr** del programa que
falló (`_shortError`; wf-recorder al arrancar escribe varias de diagnóstico —qué
código, qué filtro, si activó el dmabuf— y la que importa es la última). Y se
reabre el panel de configuración, que es donde está el botón y el texto del error,
en vez de dejar el fallo solo en una notificación que ya se habrá perdido.

> **En el modo ventana el mensaje es el del binario, tal cual.** `niri-window-rec`
> ya escribe su motivo en castellano y con sentido —*«esa ventana ya no está
> abierta»*, *«el video de la ventana se cortó»*—, así que `_failMsg()` lo enseña él
> solo, sin el *«niri-window-rec terminó con el código 1»* delante, que no aportaría
> nada. Solo cuando **no** hay stderr (una muerte por señal, por ejemplo) se cae a la
> frase del código. Y el nombre del programa que sale en esas frases es
> **paramétrico** (`{p}`, de `Record._recorderName`): decir «wf-recorder se estrelló»
> con una grabación de ventana sería nombrar a un programa que no ha corrido.

Lo del código de salida tiene un detalle que no es evidente: **Quickshell no
devuelve 128+señal como hace un shell, sino el número de la señal tal cual**
(medido en esta máquina: SEGV→11, SIGINT→2, SIGTERM→15, salida limpia→0). Por
eso un 11 se puede nombrar —«wf-recorder se estrelló»— en vez de llamarlo «error»
a secas. Importa de verdad: grabando una región se ha visto a wf-recorder
estrellarse al rematar, sin decir absolutamente nada en su stderr, y sin esto el
usuario recibía el mismo texto que si hubiera puesto mal una bandera.

El aviso lo manda `Record.notify()` por `busctl --user call … Notify`, el mismo
camino que los scripts de captura: la shell **es** el servidor
`org.freedesktop.Notifications` de la sesión, así que un proceso que avisa desde
dentro se avisa a sí mismo por el camino normal (banner + historial).

### La ranura de la burbuja

La fila de burbujas queda `[medios] [pill] [estado]`, y cada `x` va
pegada a la suya: la de estado a la derecha del pill (`island.x + island.width +
8`), y los medios a la izquierda (`island.x − 8 − ancho`). El indicador de
espacios ya no ocupa ranura: es una expansión transitoria del propio pill (estado
`workspaces`, ver «Espacios de trabajo»), así que no hay una tercera `x` que
anclar ni un `reveal` que pese en la de los medios.
Ninguna lleva `Behavior` en la `x` ni asignación a mano,
por el motivo que la fila deja escrito en «La fila son dos burbujas»: durante el
morph el ancho ya se reparte en 380 ms, así que un suavizado encima solo haría que
la `x` fuera detrás del ancho. Y `onWidthChanged` es peor, porque en la
inicialización `island.x` todavía vale 0, la asignación **pisa la binding** y la
burbuja se queda clavada contra el `Math.max` del borde izquierdo para siempre
(pasó: quedó en `x=10`).

El grabador **no tiene burbuja**, así que ni se esconde con el panel de medios ni
cede ranura en la fila: sus dos paneles (config y control) nacen del pill central
y la cuenta es una cara del propio pill. Y desde que el temporizador se mudó al
pill, tampoco. Lo que se lee es `Record.active` y no
`Record.recording`, porque mientras se pegan los trozos la grabación ya ha parado
y aún así no se puede arrancar otra ni tocar los ajustes: `active` cubre «graba o
está guardando» y se apaga solo cuando no queda nada que hacer, al terminar de
pegar, con la notificación avisando. El ✓ de fin se lo pide a `Faces`
(`relayTo`), que es quien tiene el `Timer` y decide a qué cara vuelve: la que
hubiera, no necesariamente la hora. Al arrancar no hay relevo, solo `pick(1)`: la
cara se queda mientras la grabación siga viva.

`PanelCatcher` replica una sola silueta para el grabador, `recordX`, porque los
dos paneles comparten estado y medidas. `recordX` lee
`Settings.islandRecordWidth` y no `islandTimerWidth` —hoy no valen lo mismo,
380×230 contra 320×172, que es justo el caso que se quería dejar abierto cuando
sí coincidían—: son dos claves distintas para dos paneles que coincidían, y si uno
se redimensiona la silueta del otro no debe moverse con él. Por eso
`recCfgOpen` y `recOpen` se funden en un `recOpen` a secas: eran dos siluetas
distintas para la misma forma. Y por el mismo motivo el temporizador usa
`timerOpen` (`configOpen || expanded`) y `timerX`, y no comparte silueta con el
grabador aunque midieran igual.

> El panel de control del grabador **no** va en la ranura exterior de las
> burbujas, y no por capricho: esa ranura la ocupan los medios por fuera (el
> aviso de espacios es transitorio, dentro del pill), y no hay nada que cederles
> el sitio. Poner
> el control allí lo dejaría suelto al lado del pill, que es justo el sitio que el
> atajo promete. Va en `recordX`, la del pill.

### Las tres caras del pill: hora ⇄ grabación ⇄ temporizador

En reposo el pill sigue siendo el de siempre, los 150×36 de siempre con la hora
en medio. Lo que hay dentro son **tres caras** en el mismo sitio que apagan las
demás, no tres superficies: la hora, la grabación (un punto rojo y la cuenta,
como un cronómetro) y el temporizador (un anillo y la cuenta), las tres dentro de
`Island.qml/faceBox`. Se apagan y se encogen **por grupo** (la caja entera) y no
por cara, para que no puedan verse a la vez durante el cambio.

**Una sola a la vez, y la elige quien la está mirando.** La rueda y el encendido la
eligen; el clic del pill no la elige, solo la enseña mientras dure el panel. Como la
elección es de las tres, vive
en un servicio de las tres, `services/Faces.qml`, y no ni en la vista ni en uno
de los dos servicios: antes el grabador tenía su `face` de 0 a 1 y el temporizador
la suya puesta mientras hubiera cuenta, y con los dos en marcha no había nada que
elegir —la del cronómetro estaba forzada y desde ella no se volvía nunca a la
hora—. Dos banderas, una por servicio, no pueden decir «la tercera».

- **Cinco cosas la mueven, y solo cinco**: tres tuyas —la rueda, el **encendido**
  de la cuenta o de la grabación (que por eso manda sobre lo automático) y el
  **clic que abre el pill**, que es el único de los tres que no elige— y dos de la
  shell: el **✓ del grabador** (y su descarte, que solo lo acorta) y la **caída a la
  cara de por defecto** cuando la elegida deja de existir. El clic es el único de los
  tuyos que no elige: su hora es una mirada, no un destino (ver el punto siguiente).
  Nada más, que es lo que hace falta para que el pill no se mueva solo mientras uno
  lo está mirando.
- **Encender lo pone**, y es lo que hace que apagar y volver a encender se note: con
  la hora puesta a mano, encender la cuenta o la grabación pone su cara igual que si
  no hubiera elección, y al revés también —puesta la de la cuenta, grabando se ve la
  cuenta, no la grabación—. Antes la elección era más fuerte que lo que acababa de
  empezar, así que cancelar la cuenta y volver a encenderla se quedaba en la hora
  con la cuenta corriendo detrás. Y el relevo de arranque que hubo antes tapaba la
  cara cuatro segundos y volvía, que con una cara elegida a mano era peor que no
  hacer nada.
- **Abrir el pill es mirar la hora, y mirarla es solo mientras se mira**: la hora la
  pone **el panel al abrirse** (`Today.open()` → `Faces.openHour()`) como un **relevo
  sin reloj**, que no se acaba solo sino al cerrarse el panel
  (`Today.close()` → `Faces.closeHour()`). Está en el servicio y no en el `onClicked`
  del pill a propósito, porque el panel se abre también desde un aviso y desde el
  verbo del calendario, y esos tienen que enseñar la hora igual que el clic. Por eso
  el pill en reposo vuelve a lo que hubiera —la grabación si hay una grabación, la
  cuenta si hay cuenta— y se sigue con lo que estaba, en vez de quedarse clavado en
  el reloj con algo corriendo detrás, que es justo lo que se abre para mirar. Con el
  panel abierto el relevo aguanta lo que dure: un OSD o un aviso que se cuelen no se
  lo llevan, porque el panel sigue abierto. No lo es un `pick()` ni un
  `reconcile()`: no elige y no pregunta si la cara elegida existe, dice «esta,
  mientras esté abierto». Y si con el panel abierto alguien elige o enciende algo,
  ese `pick()` se lleva el relevo por delante como a cualquier otro, que es lo que
  tiene que pasar: lo que se enciende es lo que se ha pedido mirar.
- **Apuntarse una cara pasa siempre por `pick()`** (la rueda, los dos encendidos y el
  verbo `face hora|rec|timer`), que se lleva por delante el relevo antes de apuntar
  nada: quien elige o enciende está mirando, y lo que quiere es lo que está pidiendo,
  no el aviso que se le interpuso. Los dos relays que no son elección de nadie —el ✓
  del grabador y la hora del panel— van aparte y tienen su bandera (`held`) para poder
  acabar de manera distinta: el ✓ con su `Timer` de 3 s, la hora con el cierre del panel.
- **El modo automático** (`face = -1`) es el estado de partida: el pill enseña lo
  que esté pasando, con la grabación primero —es lo único que se puede perder—,
  luego la cuenta y por último la hora. Así el pill se comporta como antes de que
  existieran estas caras, y quien quiera otra cosa la elige con la rueda. Si la
  cara elegida se queda sin objeto (grabación parada, cuenta cancelada) se vuelve
  al modo automático: una elección que ya no señala nada no tiene por qué seguir
  mandando.
- **Dónde se elige**: en el `onWheel` del `MouseArea` del pill (`pillClick`). Ni
  un `WheelHandler` aparte ni más gestos: en `DateWheel` y `NotifHistory` hace
  falta porque hay dos cosas compiten por el gesto (la tarjeta y los márgenes) y
  el handler está **encima**; aquí el pill es el único que lo recibe.
- **Qué se acepta**: el vertical y el horizontal, porque en el ratón es lo
  natural y en el touchpad también, y hacerlos distintos sería recordarlo.
- **Cuántas veces**: **una por gesto**, con `WheelGesture.pulso` (ver «La rueda
  cuenta gestos, no eventos»). El touchpad manda una ráfaga de eventos en vez de
  uno, así que sin esto la cara cambiaría treinta veces seguidas, se anularían
  entre sí y el pill acabaría en una que no depende de lo que se ha hecho.
- **Por dónde anda**: por una **línea**, no por un círculo cualquiera. El orden es
  el de la prioridad automática —**grabación → temporizador → hora**—, porque es el
  mismo criterio: primero lo que se puede perder, y la hora al final, que es el
  estado de reposo. Hacia delante se baja por la línea y al llegar a la hora se
  vuelve a empezar por la grabación; hacia atrás se sube, que no es lo mismo que
  girar al revés. Y el orden no son tres números sueltos: es una lista
  (`linea`) de la que sale además la cara de por defecto, así que el modo
  automático y la rueda no pueden acabar diciendo cosas distintas.
- **A cuál se pasa**: a la siguiente de la línea que **exista**, saltando las que
  no. Con una sola cuenta en marcha la línea son dos pasos (hora ⇄ cuenta) y con
  las dos a la vez tres. Dos gestos seguidos en el mismo sentido se quedan en la
  misma cara en vez de rodearla, que es lo único razonable cuando no hay una
  tercera que enseñar. Sin nada en marcha no hay a dónde ir y la rueda no hace
  nada: el único destino posible sería la hora, que es la que ya se ve, así que
  ni se mueve el pill ni se apunta nada —apuntarse el reloj sin haberlo pedido lo
  dejaría clavado para lo que venga después, y una grabación que empezara luego
  enseñaría su cara solo el rato del ✓— (y el gesto lo traga igual el `MouseArea`,
  que es su dueño).

Las medidas no cambian: el grupo punto + `mm:ss` ronda los 90 px de los 150 del
pill y el del anillo + cifras, menos todavía, así que ninguna de las dos caras
necesita hacerlo crecer ni tocar `islandCollapsedWidth`. Y las tres usan el mismo
`font.pixelSize` (`Math.min(19, root.height * 0.44)`), para que la cuenta se
agrande y se encoja con el pill igual que la hora en la vista «hoy».

### La rueda cuenta gestos, no eventos

Un conmutar con la rueda es facilísimo de hacer mal, y con el touchpad se nota al
primer uso. El ratón manda **un evento por muesca** (`angleDelta` de 120), pero el
touchpad manda una **ráfaga de microcortes** mientras el dedo se mueve: un swipe
de tres centímetros llega como treinta eventos de tres. El código que actúa en
cada evento hace treinta cosas seguidas —treinta pasos de cara se anulan entre
ellos y el pill acaba en una cara que no depende de lo que se ha hecho, y treinta
saltos de día de golpe—, y el gesto se ve como que no hace nada. Por eso la rueda
de la shell no cuenta eventos sino **gestos**, con
`components/widgets/WheelGesture.qml`:

- **Umbral de 120**, que es la muesca del ratón. Con rueda no cambia nada (una
  muesca sigue siendo un gesto) y con el dedo hace falta un movimiento de verdad,
  en vez de un roce que se cuela al pasar el cursor por encima.
- **Dos formas, porque son dos cosas distintas.** `pulso` → un paso por gesto
  **con su signo**, para lo que anda por una línea y no se puede saltar (las caras
  del pill): dos pasos dentro del mismo gesto se anulan y el usuario ve un
  parpadeo, y además bajar tiene que acabar en un sitio distinto de subir, así
  que el signo no se puede perder por el camino. `pasos` → un salto por diente,
  para lo que **avanza** (el día del carrusel), que así se mueve en proporción al
  dedo y con la rueda sigue siendo un día por muesca.
- **El signo y el eje se cuentan con la misma regla en las dos.** Las dos formas
  suman el delta de `_delta()` y el signo sale de lo **acumulado**, no del último
  evento: un dedo que empieza al revés y acaba yendo al revés del todo no se da la
  vuelta a medio camino. Y el eje se elige acumulado también —con empate manda el
  horizontal—, porque elegido evento a evento un dedo en diagonal reparte el
  movimiento y los pasos se anulan entre ellos.
- **El gesto se rearma solo** cuando el eje lleva 350 ms de silencio, sin
  temporizador: se comprueba en el evento siguiente contra la marca del anterior.
  El intercambio es que dos muescadas seguidas en menos de eso cuentan como una,
  que con el dedo es justo lo que se busca y con el ratón no se nota.
- **El eje se elige acumulado** y no evento a evento, y queda fijo en cuanto el
  gesto da su primer paso. Un dedo en diagonal reparte el movimiento entre los dos
  ejes: mirado por evento la elección cambiaría a cada coup, un día hacia delante
  y otro hacia atrás se anularían y el gesto se vería como que no hace nada. En
  horizontal además va **invertido** (`pasos(wheel, true)`), porque el contenido
  sigue a los dedos —con el dedo a la izquierda se ve lo de la derecha— y el
  `angleDelta` horizontal llega con el signo cambiado, lo mismo que al arrastrar
  con el ratón.
- **Plan B**: si un dispositivo solo manda `pixelDelta`, cuenta igual, porque con
  el umbral en 120 un píxel sigue siendo un píxel.

Los tres `WheelHandler` de scroll (la previsualización del día, la agenda y el
historial de notificaciones) **no** llevan esto: scrollear ya es proporcional, y
con el dedo un swipe debe desplazar en proporción al dedo.

## Optimización: los watchers esperan eventos; los timers solo cuando hay que contar

Los **datos del sistema** llegan por eventos, no por sondeo. Watchers de larga
vida (bloqueados en `read()`, 0 % CPU) disparan lecturas puntuales solo cuando algo
cambia de verdad. Los medios usan el servicio **nativo** de Quickshell
(`Quickshell.Services.Mpris`, integrado en el paquete desde 0.3.0): monitoriza
D-Bus sin subprocesos.

| Qué         | Watcher/evento                                   | Cuándo se lee                          |
| ----------- | ------------------------------------------------ | -------------------------------------- |
| Volumen     | `pactl subscribe` (eventos del servidor Pulse)   | al llegar `change on sink`             |
| Brillo      | `udevadm monitor --kernel --subsystem=backlight` | al llegar `change` de cualquier device; ante `add`/`remove` vuelve a sondear la lista |
| Batería     | `udevadm monitor --kernel --subsystem=power_supply` | al cambiar algo el kernel (+ red de seguridad de 5 min) |
| Red         | `nmcli monitor` (NetworkManager)                 | ante cualquier evento de estado        |
| VPN         | el MISMO `nmcli monitor` (comparte watcher)      | con la red: el túnel sale de `dev status` |
| Medios      | `Quickshell.Services.Mpris` (D-Bus, en proceso)  | NameOwnerChanged / PropertiesChanged de reproductores |
| Pantalla completa | `EventStream` de niri (en proceso)          | al llegar evento de ventana; + vigía de 5 s |
| Espacios de trabajo | `niri msg --json event-stream` (igual que Fullscreen) | al llegar evento de espacios o ventanas; + vigía de 5 s |

**La agenda no está en esa tabla a propósito.** `events.json` no son datos del
sistema sino un fichero del propio usuario: `Events.qml` lo lee una vez al
arrancar y lo escribe entero en cada cambio, así que no hay nada que esperar y
nada que vigilar. Antes sí estaba, con `scripts/events.py` lanzado por evento;
quedó así cuando el proceso detrás era el que tenía que enterarse de los
cambios. Ahora el que se entera es el propio fichero.

**La VPN tampoco, y por la misma razón pero al revés.** No está porque no
necesita watcher propio: el túnel aparece en la misma salida de `nmcli dev status`
que el wifi, y `Network.qml` ya la filtraba, así que `vpnActive` se actualiza con
los mismos eventos que la red. Un `Vpn.qml` con su propio temporizador habría
sido un proceso extra para releer lo que ya estaba leído; ver «VPN».

Lo que **sí** son timers no es sondeo del sistema, sino tres cosas distintas, y
conviene no confundirlas:

**1. Timers de "red de seguridad"** (4, sin condición; custo despreciable):

| Dónde | Periodo | Para qué |
| ----- | ------- | -------- |
| `Battery.qml` | 5 min | red de seguridad del watcher udev |
| `Fullscreen.qml` | 5 s | si muere el `EventStream` de niri, lo revive y repregunta el estado |
| `Workspaces.qml` | 5 s | igual que `Fullscreen`: revive el `event-stream` de niri y repregunta espacios y ventanas |
| `EventEditor.qml` | 60 ms | guard de foco del formulario, con la hoja abierta |

**2. Timers de representación**: reevalúan una *binding* para que algo se mueva.
No leen nada del sistema ni lanzan procesos, así que su coste es de CPU pura y
cero subprocesos. Todos gated por el estado que realmente se está viendo:

| Dónde | Periodo | Corren mientras… |
| ----- | ------- | ---------------- |
| `Media.qml` | 250 ms | algo suena (posición del reproductor) |
| `Chrono.qml` | 200 ms | la cuenta está en marcha |
| `Record.qml` | 200 ms | se está grabando y sin pausar |
| `IslandWindow.qml` | 60 ms | el menú de captura está abierto y sin overlay |
| `ChronoPanel` · `RecordPanel` · `LauncherMenu` · `WallpaperMenu` · `ChronoOptions` · `RecordOptions` · `PowerMenu` | 60 ms | su panel está abierto (`root.opened` / `Chrono.expanded` / `Record.expanded` / `root.visible`) |
| `NotifHistory.qml` | 30 s | la vista «hoy» está abierta (`Today.active`) |
| `Network.qml` | 15 s | el radio wi‑fi está encendido, y sin escaneo RF (`nmcli dev wifi list --rescan no`, usa la caché de NetworkManager) |
| `Screenshot.qml` | 120 ms | el selector de región/ventana está abierto o hay una grabación en marcha (el polledor pregunta a niri; se para a mano en cuanto no hacen falta) |
| `Launcher.qml` | 2 min | el lanzador de apps está abierto |

**3. Timers y animaciones de un solo disparo**: lo que dispara una vez y se para
solo, porque su trabajo es un esperado, no un ritmo. Son los 3 `Timer` con
`repeat: false` (los 3 s y el `scanSeconds` de `BtWatch`, y los 5 s del
«Deshacer» de `Events`) y las ~330 animaciones (`Behavior on …`, `NumberAnimation`
de margen, las del fundido del OSD…), todas de un disparo porque ninguna lleva
`loops`. El de 60 ms que asienta el día al soltar la rueda, el de 5 s del
«Deshacer», el de 150 ms del filtro nocturno, el de 350 ms de asentamiento del
brillo, y los de 250/200 ms de margen para que el compositor recorra el overlay
de captura antes de lanzar `grim`, son de este grupo. Ninguno se repite por su
cuenta.

> Aquí ya no queda ningún **watchdog de proceso**: el de 45 s de la cola de
> `events.py` desapareció con el script (`Events` es síncrono, así que si algo se
> cuelga se ve en el log, no hace falta vigilarlo), y el resto de esperas son
> `Animation` de un disparo.

> **Dos trampas que ya están corregidas y conviene no reintroducir:**
> `Item.visible` **no se hereda** de los padres, así que `running: root.visible`
> dentro de un componente que nadie le asigna `visible` es `true` de por vida
> (era el caso de `NotifHistory`). Y el `Timer` del lanzador corría cada 2 min
> con la isla cerrada, lanzando un `sh` más ~30 subprocesos para nada; ahora
> re-escanea **al abrir** el lanzador y solo refresca en bucle mientras está
> abierto.

Las teclas multimedia llaman al IPC de la shell (acción inmediata + OSD); los
cambios externos (`wpctl`/pavucontrol, `brightnessctl`) abren el OSD al
instante vía watcher. Si un watcher de volumen o de brillo muere, se reconecta
solo a los 2 s (`Delayer { threshold: 2000 }` + `onDone` → relanzarlo), que es lo
único que queda de `Delayer` como reintento; el resto de sus usos son el
auto-cierre de los OSD y del banner.
