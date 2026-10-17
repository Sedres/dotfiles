# Panel de ajustes

La ventana donde se configura el escritorio: **niri y la shell en la misma columna**.
Un solo programa, en vez de un panel para cada cosa, porque la mitad de los ajustes
que se tojan a menudo son de los dos: el color del acento lo usan la barra y los
bordes de las ventanas, y el tamaño de la isla se nota junto a la barra.

El panel **no escribe los ficheros directamente**. Habla con la shell por IPC, y la
shell es la que escribe. Para niri escribe sus `.kdl` con un ciclo de carga y
confirmación propio, y recargar el panel no se lleva por delante lo que el otro esté
escribiendo.

## Los apartados

Están en **tarea**, no en archivo. El corte por programa —niri aquí, la shell allá—
describe el código y no dice nada a quien busca: al que quiere cambiar el aspecto le
da igual si el ajuste vive en un `.kdl` o en un JSON.

| Apartado | Qué hay dentro |
|---|---|
| **Conectividad** | Wi‑Fi y Bluetooth, con las redes a la vista y los dispositivos emparejados |
| **Apariencia** | Colores, la barra de arriba, los fondos, el marco de las ventanas y la animación |
| **Escritorio** | Distribución, foco y navegación, y los atajos de niri |
| **Dispositivos** | Teclado, ratón y puntero, y touchpad |
| **Herramientas** | Lanzador, los paneles de la píldora (portapapeles, emojis y calculadora), temporizador, grabación y capturas |
| **Avisos** | El aviso de volumen y luz, y las notificaciones |
| **Sistema** | Energía y bloqueo, el arranque de niri, el idioma y la luz nocturna |

El orden es el de la frecuencia con la que se buscan. **Conectividad** va primero
porque es lo que se mira cuando algo *no funciona*, y en una lista donde casi nada
se toca nunca esa pregunta llega antes que cualquier otra. Le siguen lo que se
cambia por gusto (**Apariencia**, **Escritorio**, **Dispositivos**), lo que se abre
a diario desde la píldora (**Herramientas**), lo que aparece solo (**Avisos**) y, al
final, **Sistema**: energía, bloqueo y arranque se tocan apenas, y sus ajustes son
comandos —«qué hago al apagar»—, no interruptores.

**Ningún apartado tiene una sola sección.** Antes eran nueve, y **General**,
**Atajos** y **Sesión** quedaban con una tarjeta colgando bajo un encabezado
grande, que parece un resto más que un apartado. Ahora son siete y cada uno reúne
al menos dos secciones: el idioma y la luz nocturna se fueron a **Sistema**, los
atajos a **Escritorio** (son *cómo* se maneja lo que hay encima) y «Sesión» dio su
nombre y su hueco a **Sistema**. Dentro de cada apartado también se juntaron las
secciones de un solo ajuste con quien compartía tema —las esquinas activas con la
navegación, el puntero con el ratón, y los tamaños del portapapeles, los emojis y
la calculadora en una sola tarjeta—.


Las redes y los dispositivos son **filas de acción**, no ajustes: se crean al entrar
en el apartado y no cuentan en el «N ajustes» de la cabecera, porque no lo son.

## Buscar

El buscador cruza los dos programas a propósito: quien busca «el color del acento»
no debería tener que saber si eso vive en un `.kdl` o en un JSON. Busca en la
etiqueta, en la descripción, en la unidad y en el nombre de la sección.

## Los atajos

El apartado **Escritorio** no usa el motor de ajustes para su sección de teclas. Un
atajo no es `clave valor`: es una tecla, una acción con sus argumentos y cuatro
opciones que se guardan juntas, y se agrupa por categorías que no son las del panel.
Así que tiene su propia lista (`components/BindsEditor.qml`), con un formulario por
atajo (`components/BindEditor.qml`).

Las categorías **no se inventan**: se leen de los comentarios `// ── … ──` del propio
`~/.config/niri/conf.d/keybinds.kdl`, para que lo que se ve al editar aquí sea lo
mismo que lo que se ve al abrir el archivo a mano. Dentro de cada categoría, el «+»
de la cabecera añade un atajo **en esa categoría**, y cada fila se abre con el lápiz
(editar) o se borra con la papelera.

En el formulario se cambia la **combinación** —se captura la tecla que pulses y se
traduce al nombre de libxkbcommon que espera niri (`Slash`, `Prior`, `BackSpace`,
`XF86AudioRaiseVolume`…), porque el código numérico de Qt no sirve—, la **acción**
(una orden de niri, un `spawn` con programa y argumentos, o un `spawn-sh` con una
cadena de shell) y las **opciones**: funcionar con la pantalla bloqueada, repetir al
mantener, responder con los atajos inhibidos, el tiempo mínimo entre pulsaciones y el
título en el overlay.

El trabajo de KDL lo hace **`scripts/niri-binds.py`** (`dump`, `set`, `add`,
`remove`): es el único que sabe leer y reescribir el archivo, y **preserva los
comentarios, la sangría y el comentario de cola** de cada bind. La identidad de un
atajo es su línea de inicio. Las órdenes se **serializan** en una cola —dos ediciones
seguidas no se pisan— y, cuando la cola se vacía, se recarga niri con
`niri msg action load-config-file`, así que el cambio se aplica en vivo.

La cabecera de la sección cuenta **«N atajos»** en lugar de «N ajustes», y no enseña
el chip de «Cambiados»: aquí todo se guarda solo, en el momento.

## Los selectores

Tres de los ajustes que se escribían de memoria son desplegables —el tema del
cursor, la fuente de iconos y la terminal— y las listas **no son una constante del
panel**: se leen de la máquina, porque «las fuentes que hay» es distinto en cada una.
Se vuelven a pedir cada seis horas, que es lo que tardan en aparecer las nuevas.

El **selector de color** enseña el contraste del color elegido contra el fondo, con
el mínimo que le toca a cada fila: 4.5:1 para texto y 3.0:1 para bordes. El fondo no
tiene mínimo, porque es el color contra el que se mide todo lo demás. El alfa se
compone contra el fondo antes de medir: `#ffffff40` es blanco al 25 % y da 2.0:1, no
los 21:1 que saldrían si se midiera como si fuera opaco.

## Arrancar

```sh
qs -c settings-panel
```

Desde el atajo, con el script, que es lo que lo hace funcionar de verdad:

```sh
settings-panel/scripts/settings-panel.sh toggle     # abrir/cierra (Mod+.)
settings-panel/scripts/settings-panel.sh openPanel
settings-panel/scripts/settings-panel.sh closePanel
```

## IPC

```sh
qs -c settings-panel ipc call panel <verbo> [args…]
```

| Verbo | Qué hace |
|---|---|
| `ping` | contesta `ok`; no toca nada. Lo usa el script para saber que la instancia vive |
| `toggle` / `openPanel` / `closePanel` | la ventana |
| `section <id>` | salta a una sección |
| `search <texto>` | filtra por el buscador |
| `onlyModified on\|off` | solo lo que has cambiado |
| `get <id>` / `setValue <id> <valor>` | leer y escribir un ajuste |
| `action <id>` | pulsa una fila de acción: `colores-del-fondo`, `buscar-redes`, `buscar-dispositivos` |
| `restore <sección>` | devuelve una sección a como estaba al abrir el panel |
| `state` | `ready=`, `baseline=`, `modificados=`, `group=`, `section=`, `niriErr=`, `accion=`, `paleta=` |
| `layout` | qué apartados hay en la sección abierta, con cuántos miembros vivos deja cada filtro |

`state` es el verbo para saber qué está pasando: si `niriErr` viene relleno, el
`.kdl` no se ha podido escribir o leer, y `modificados` cuenta lo que difiere de como
estaba al abrir el panel.
