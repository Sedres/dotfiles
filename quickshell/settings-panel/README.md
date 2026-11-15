# settings-panel

Panel de ajustes v2 de la shell. Es un proceso aparte (se abre y se cierra; ~100 MB por instancia, por eso no arranca con la sesión) que configura la shell por IPC y edita `~/.config/niri/conf.d/*.kdl`.

## Estructura

- `shell.qml` — ventana flotante de niri, sidebar + páginas.
- `services/` — singletons: `NiriConfig` (motor de conf.d), `BindsConfig` (keybinds), `ShellConfig` (settings.json de la shell), `ConfigPanel`, `Devices`, `Profiles`, `Theme`, `Lang`, `Picker`, `WallpaperPalette`, `Catalogos`.
- `ui/` — widgets de formulario (Slider, Dropdown, KeyCapture, BindsPage, …).
- `scripts/` — `niri-dump.py`, `niri-set.py`, `niri-binds.py`, `cursor-sync.py`, `settings-panel.sh`.
- `profiles/` — perfiles JSON (no versionados).

## Arranque

`settings-panel.sh toggle` (lo que usa `Mod+.`): levanta la instancia si no vive y pide el toggle por IPC. Ver el script para el porqué de no usar `qs ipc call` directo.

## Ver también

- [`../README.md`](../README.md) — índice de la configuración.
- [`../shell/ARCHITECTURE.md`](../shell/ARCHITECTURE.md) — arquitectura de la shell.