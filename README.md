# dotfiles — configuración de WolfArch (~/.config)

Configuración completa versionada **en vivo**: este repositorio **es**
`~/.config` tal cual, así que lo que edites aquí queda en el repo.

Lo que **no** vive en `~/.config` (los dotfiles de `~` y los snapshots de
`/etc`) está en `sistema/` — ver `sistema/README.md`.

## Guardar cambios

```bash
cd ~/.config
git add -A && git commit -m "…" && git push
```

O, para refrescar además `sistema/` (dotfiles de `~` y `/etc`) y subirlo todo:

```bash
~/.config/sistema/guardar.sh "qué he cambiado"
```

## Qué NO se versiona

Datos y cachés de apps (Chrome, Discord, VS Code, YouTube Music…) y secretos
(`gh/`, `pulse/`, `opencode/service.json`). El detalle está en `.gitignore`.
