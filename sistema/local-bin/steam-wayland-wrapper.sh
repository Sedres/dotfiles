#!/bin/bash
# Asegura que Xwayland (xwayland-satellite) esté listo antes de lanzar Steam
export DISPLAY=:1
for i in $(seq 1 20); do
    if xrandr --display :1 >/dev/null 2>&1; then
        break
    fi
    sleep 0.5
done
exec env PROTON_ENABLE_NVAPI=1 /usr/bin/prime-run /usr/bin/steam "$@"
