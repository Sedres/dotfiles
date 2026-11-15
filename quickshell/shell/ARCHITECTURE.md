# Arquitectura de la shell

## Estructura
- `shell.qml`: punto de entrada, IpcHandler, integración de superficies.
- `components/island/`: UI del pill y sus superficies (PowerMenu, WallpaperMenu, LauncherMenu, ...).
- `components/widgets/`: widgets reutilizables (StdioProcess, LevelBar, ...).
- `services/`: singletons (Settings, Theme, Themes, Surfaces, Audio, ...).
- `scripts/`: binarios y scripts auxiliares (bluenight, system_usage.sh, smoke_test.sh).

## Convenciones
- Todo el código en español; comentarios explican el "por qué".
- Servicios exponen `open()` / `close()` / `toggle()` y `isOpen` (bool).
- Superficies se registran en `services/Surfaces.qml` (order, active, morphs, _close).
- Dimensiones del pill por superficie: `Settings.surfaceSizes.<nombre>.{width,height}`.
- Procesos cortos: usar `components/widgets/StdioProcess.qml`.
- Colores/fuentes no configurables: `Theme.qml`. Configurables: `Settings.qml`.
- Temas: `Themes.qml` es solo el catálogo (paleta + cristal). El tema activo y sus
  valores se guardan en `Settings`; los componentes leen `Settings.surface`,
  `Settings.glassEdge`, etc., nunca `Settings.background` a pelo, para que el
  mismo widget sirva en modo opaco y en modo cristal.
- El cristal decorativo vive en `components/widgets/GlassOverlay.qml`; el blur
  real (opcional) se pide en `IslandWindow.qml` con `BackgroundEffect.blurRegion`.
- Cambiar de tema: `qs -c shell ipc call shell theme <nombre>` (o `tema <nombre>`).

## Smoke test
Ejecutar `shell/scripts/smoke_test.sh` (arranca la shell 6 s y comprueba que no se cae).

## Añadir una superficie nueva
1. Crear servicio con `isOpen`, `open()`, `close()`, `toggle()`.
2. Registrar en `Surfaces.qml` (order, active, morphs, _close).
3. Añadir entrada en `Settings.surfaceSizes`.
4. Añadir estado en `Island.qml` (State + transitions).
5. Añadir contenido en `components/island/`.
6. Añadir IpcHandler en `shell.qml` y atajo en niri.