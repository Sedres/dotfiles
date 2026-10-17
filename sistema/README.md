# sistema/

Lo que **no** vive dentro de `~/.config`, en el mismo repo (el repo es
`~/.config` versionado en vivo).

- `home/` — dotfiles de `~`: `.bashrc`, `.bash_profile`, `.bash_logout`,
  `.gitconfig`, `.npmrc`, `.face.icon`, `.nvidia-settings-rc` y `.icons/`
  (temas de cursor Vision-Black/White). Se refrescan desde `~` con `guardar.sh`.
- `etc/` — **snapshots de referencia** de `/etc` (no se restauran solos):
  `sddm.conf.d/` (variables de SDDM), `kernel/cmdline` (línea de comandos del
  UKI), `mkinitcpio.conf` (HOOKS) y `pacman.d/hooks/launcher-refresh.hook`.
- `guardar.sh` — refresca `home/` y `etc/` desde el sistema y hace commit+push
  de **todo** el repo.

## Guardar cambios

```bash
cd ~/.config/sistema
./guardar.sh "qué he cambiado"   # o sin argumento: commit con fecha
```

El resto de la configuración (la shell, niri, `proyectos/`, las apps…) es el
propio `~/.config` versionado en vivo, así que basta con un commit normal en
`~/.config`; `guardar.sh` también lo sube todo de una vez.
