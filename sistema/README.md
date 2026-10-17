# sistema/

Lo que **no** vive dentro de `~/.config`, en el mismo repo (el repo es
`~/.config` versionado en vivo).

- `home/` — dotfiles de `~`: `.bashrc`, `.bash_profile`, `.bash_logout`,
  `.gitconfig`, `.npmrc`, `.face.icon`, `.nvidia-settings-rc` y `.icons/`
  (temas de cursor Vision-Black/White).
- `local-bin/` — **scripts** de `~/.local/bin` (el pipeline de temas
  `paleta-matugen.py`, `kitty-matugen.sh`, `foot-matugen.sh`,
  `accent-system.sh`, `gtk-accent.sh`, `papirus-accent.sh`,
  `install-vision-cursor` y los `screenshot-*.sh`). Los **binarios**
  (`artcraft-launcher`, `matugen`, `starship`) y los enlaces (`npm`, `npx`) NO
  se versionan: son programas, no configuración.
- `applications/` — `.desktop` propios de `~/.local/share/applications`
  (`ai.storyteller.*`, `claude-code-url-handler`, `code`). El `mimeinfo.cache`
  generado y el `mimeapps.list` vacío se dejan fuera.
- `etc/` — **snapshots de referencia** de `/etc` (no se restauran solos):
  `sddm.conf.d/` (variables de SDDM), `kernel/cmdline` (línea de comandos del
  UKI), `mkinitcpio.conf` (HOOKS) y `pacman.d/hooks/launcher-refresh.hook`.
- `guardar.sh` — refresca todo lo anterior desde el sistema y hace commit+push
  de **todo** el repo.

## Guardar cambios

```bash
cd ~/.config/sistema
./guardar.sh "qué he cambiado"   # o sin argumento: commit con fecha
```

El resto de la configuración (la shell, niri, `proyectos/`, las apps…) es el
propio `~/.config` versionado en vivo, así que basta con un commit normal en
`~/.config`; `guardar.sh` también lo sube todo de una vez.

## Lo que NO está aquí (a propósito)

- AppImages de `~/Applications` (`gridcraft`, `photocraft`, `wordcraft`): son
  programas de ~180 MB, se reinstalan desde sus fuentes.
- `~/.local/share/` en general (flatpak, keyrings, pki, iconos, fuentes…):
  datos de apps o credenciales.
