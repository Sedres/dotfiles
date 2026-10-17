# plymouth-shell — tu fondo + tu acento en el arranque

Splash a juego con todo lo demás: el fondo actual oscurecido al 22% (el velo de
la pantalla de bloqueo) y un arco de acento girando en el centro. Sin logos.

## Ficheros

| Fichero | Qué es |
|---|---|
| `shell.plymouth` | descriptor del tema |
| `shell.script` | coloca el fondo a pantalla y anima el arco (fijo, no se toca) |
| `wallpaper.jpg` | tu fondo a 1920x1080 con el velo cocinado (**generado**) |
| `spinner.png` | arco de acento de 128 px (**generado**) |
| `boot-sync.sh` | regenera las dos imágenes desde tu `settings.json` |
| `instalar.sh` | instala el tema + reconstruye el UKI (root) |
| `previsualizar.sh` | ver el splash sin reiniciar (root) |

## Instalar

```bash
cd ~/plymouth-shell
./boot-sync.sh --mostrar   # comprueba fondo y acento
sudo bash ./instalar.sh    # tema + UKI
./boot-sync.sh --instalar  # sync automático (sin sudo)
sudo reboot
```

El primer ~1s tras la BIOS siempre es negro: el kernel aún no pinta nada.

## Si cambias de fondo o de acento

El `.path` regenera las imágenes solo. Si tienes `NOPASSWD` para
`mkinitcpio -P`, reconstruye solo; si no, te avisa y lo aplicas con:

```bash
sudo mkinitcpio -P
```

Para NOPASSWD (una vez, con `visudo`):

```
sedres ALL=(ALL) NOPASSWD: /usr/bin/mkinitcpio -P
```

## Vuelta atrás

```bash
sudo plymouth-set-default-theme -R msi-ring
```

(El tema `msi-ring` del otro chat queda intacto.)
