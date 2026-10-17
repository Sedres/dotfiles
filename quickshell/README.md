# Quickshell Desktop — barra e island para niri, con su panel de ajustes

Dos programas de [Quickshell](https://quickshell.outfoxxed.me/) que entre los dos
son el escritorio: la barra con la isla que sustituye a `waybar`, y el panel donde
se configura todo —el de la shell y el de niri— en la misma ventana.

Viven en `~/.config/quickshell/`, que es donde Quickshell los busca por nombre, así
que arrancan con `qs -c shell` y `qs -c settings-panel` sin más configuración. No
hay enlaces raros ni rutas raras: lo que hay aquí es lo que se ejecuta.

```
~/.config/quickshell/
├── shell/              la isla, los avisos, las herramientas
├── settings-panel/     el panel de ajustes de niri y de la shell
└── apps.ignore         (enlace a dotfiles) qué apps NO ofrece el lanzador
```

## Por qué dos programas y no uno

Porque no se usan igual. La shell está **siempre** en memoria —vive en la barra— y
el panel se abre y se cierra: está comentado en el arranque de niri a propósito, que
cada instancia de Quickshell son unos ~100 MB de resident memory, y pagar eso en
cada inicio de sesión para tener una ventana cerrada no tiene sentido. El atajo lo
levanta si no lo encuentra vivo (`settings-panel/scripts/settings-panel.sh`), y a
partir de ahí es un instante.

El panel además **necesita** su propio proceso: escribe en la configuración de niri
con su propio ciclo de carga y confirmación, y mezclado con el de la shell un
`reload` de uno se llevaría por delante al otro.

## Arrancar

```sh
qs -c shell            # la barra; niri ya lo hace con spawn-at-startup
qs -c settings-panel   # el panel, si lo quieres ahora
```

Desde niri:

```kdl
spawn-at-startup "qs" "-c" "shell"
Mod+Period { spawn "…/settings-panel/scripts/settings-panel.sh" toggle }
```

El atajo pasa por un script y no por un `qs … ipc call` directo porque en
Quickshell 0.3.1 el `ipc call` **no arranca** una instancia que no esté corriendo:
solo le habla a una viva. Con el panel comentado en el arranque, un `ipc call`
directo se comía el error y no pasaba nada. El script lo levanta en segundo plano y
espera su `ping` antes de pedir el `toggle`.

## Configuración

Cada programa tiene su fichero, y **no están en el repo**:

- `shell/config/settings.json` — la shell. Son unos 55 valores y `Settings.save()`
  lo reescribe entero cada vez que cambia cualquiera, así que versionarlo garantiza
  conflicto en cuanto dos máquinas tocan la misma opción. No hace falta para
  arrancar: si no está, `Settings` cae en los `default*` de `services/Settings.qml`.
- El panel **no tiene** fichero propio: lee y escribe los de la shell por IPC, y los
  de niri en sus `.kdl`.

Para arrancar con unos valores concretos:

```sh
cp shell/config/settings.example.json shell/config/settings.json
```

## Compilar

El filtro de luz nocturna (`scripts/bluenight`) es un binario y no se versiona:

```sh
make -C shell/scripts
```

## Los dos manuales

- [`shell/README.md`](shell/README.md) — la shell entera: estructura, IPC, la isla,
  los avisos, el grabador, la agenda, la grabadora, el menú de energía. Es la
  referencia de ese programa.
- [`settings-panel/README.md`](settings-panel/README.md) — el panel: sus apartados,
  sus secciones y su IPC.

## Cómo se escribe aquí

Todo el código va en **español**, y los comentarios explican **por qué**, no qué hace
la línea. Cuando algo se corrige, el comentario dice qué estaba mal: es lo que evita
volver a escribirlo dentro de seis meses.

Hay tres cosas que se sabían de memoria y que salen mal si no se recuerdan:

1. **`IpcHandler` no admite `var` en los parámetros** de sus funciones.
2. **`implicitHeight` es de solo lectura** en `Column`: no se le puede escribir.
3. **Mutar un `array` dentro de un `var` no avisa del cambio**. Hay que asignar la
   lista entera.
