# sistema/

Lo que **no** vive dentro de `~/.config`, en el mismo repo (el repo es
`~/.config` versionado en vivo).

- `home/` — dotfiles de `~`: `.bashrc`, `.bash_profile`, `.bash_logout`,
  `.gitconfig`, `.npmrc`, `.face.icon`, `.nvidia-settings-rc` y `.icons/`
  (temas de cursor Vision-Black/White).
- `local-bin/` — **scripts** de `~/.local/bin` (el pipeline de temas
  `paleta-matugen.py`, `kitty-matugen.sh`, `accent-system.sh`,
  `gtk-accent.sh`, `papirus-accent.sh`, `install-vision-cursor` y los
  `screenshot-*.sh`). Los **binarios** (`artcraft-launcher`, `matugen`,
  `starship`) y los enlaces (`npm`, `npx`) NO se versionan: son programas.
- `applications/` — `.desktop` propios de `~/.local/share/applications`.
- `icons/` — tema de iconos derivado (Papirus recoloreado para Thunar).
- `etc/` — configuración de `/etc`, copiada con su ruta relativa: `fstab`,
  `hostname`, `locale.*`, `pacman.conf`, `makepkg.conf`, `mkinitcpio.conf`,
  `modprobe.d/`, `modules-load.d/`, `udev/rules.d/`, `NetworkManager.conf`,
  `sddm.conf.d/`, `X11/`, `conf.d/`, `default/` y las dos unidades propias de
  systemd (`cpu-power-limit`, `gpu-clock-limit`). Además `kernel/cmdline` y
  `localtime.txt` (zona horaria).
  **No se copian** (a propósito): `NetworkManager/system-connections` (contraseñas
  Wi-Fi), `shadow`, `gshadow`, `crypttab`, `pacman.d/gnupg` (claves) ni `polkit`.
- `paquetes/` — `oficiales.txt` (`pacman -Qqen`) y `aur.txt` (`pacman -Qqem`):
  solo lo instalado explícitamente, sin dependencias.
- `servicios/` — `sistema.txt` y `usuario.txt`: unidades habilitadas.
- `plymouth-temas/` — tema de arranque `bgrt-clean`, instalado a mano (no es de
  paquete). Plymouth, presets de mkinitcpio y `plymouthd.conf` van dentro de `etc/`.
- `arranque/` — `loader.conf` y entradas de systemd-boot. Lo genera `arranque.sh`
  con `pkexec` (pide contraseña), porque `/boot` solo lo lee root. No se copian los
  UKI ni los initramfs: se regeneran con `mkinitcpio -P`.
- `guardar.sh` — refresca todo lo anterior desde el sistema y hace commit+push
  de **todo** el repo.
- `arranque.sh` — refresca `arranque/` y `etc-raiz/` (sudoers, useradd,
  libaudit; solo legibles por root) con Polkit. Son referencia: no se aplican solos.
- `instalar.sh` — restaura el equipo en una instalación Arch limpia (ver abajo).

Temas de SDDM y Plymouth `shell`: sus fuentes están en `proyectos/sddm-shell/` y
`proyectos/plymouth-shell/`; `instalar.sh` ejecuta sus propios instaladores.

Los binarios de las apps (`Applications/`, Steam, Chrome, etc.), las cachés y
`~/.local/share/` en general no se versionan. Tampoco credenciales: `gh/`,
`pulse/`, `opencode/secrets/`, `opencode/service.json` y `kdeconnect/` están en
`.gitignore`.

## Guardar cambios

```bash
cd ~/.config/sistema
./guardar.sh "qué he cambiado"   # o sin argumento: commit con fecha
./guardar.sh --solo-copiar       # solo refresca sistema/, sin commit ni push
```

El resto de la configuración (la shell, niri, `proyectos/`, las apps…) es el
propio `~/.config` versionado en vivo, así que basta con un commit normal en
`~/.config`; `guardar.sh` también lo sube todo de una vez.

## Restaurar en una instalación limpia

Antes, a mano: Arch instalado con tu usuario, conexión, y los repos `[cachyos]`
con `cachyos-keyring` en `/etc/pacman.conf` (la lista de paquetes incluye
paquetes de cachyos).

```bash
git clone https://github.com/Sedres/dotfiles.git ~/.config-tmp   # o usa el repo ya clonado
cd ~/.config-tmp/sistema   # o ~/.config/sistema si ya existe
./instalar.sh --simular    # muestra lo que haría, sin cambiar nada
./instalar.sh              # pide confirmación y aplica
```

`instalar.sh` hace, en orden: `paru` (si falta), `pacman -Syu`, los paquetes
oficiales y AUR, la configuración de `/etc`, los servicios, los dotfiles de `~`,
los scripts e iconos de usuario y el repositorio `~/.config`. Si `~/.config`
ya existe, guarda una copia (`~/config-antes-de-instalar-FECHA.tar.gz`, sin
credenciales ni cachés) antes de sustituir los ficheros rastreados. Cada fichero
de `/etc` distinto se guarda como `*.bak-FECHA` antes de reemplazarlo.

**No se aplican solos** `fstab`, `kernel/cmdline`, `pacman.conf`, los mirrorlists
ni `hostname`: dependen del disco o del equipo. El script los lista para que los
revises a mano. Tampoco se aplican las entradas de `arranque/`.

Al final, `instalar.sh` restaura `bgrt-clean`, ejecuta los instaladores de los
temas `shell` de SDDM y Plymouth, y lanza `mkinitcpio -P`.

Pasos manuales después:
- Credenciales: `gh auth login` y restaurar `opencode/secrets/` desde tu gestor
  de contraseñas.
- Ajustar UUID de `fstab` y `kernel/cmdline` si el disco es distinto.
- Volver a emparejar `kdeconnect` con el móvil.
- Reiniciar para aplicar drivers y servicios.
