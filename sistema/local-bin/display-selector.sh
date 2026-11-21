#!/usr/bin/env bash
# Selector de pantallas al estilo Windows (Win+P) para niri.
# Uso:
#   display-selector.sh            -> abre menú (zenity)
#   display-selector.sh pc|hdmi|extend|duplicate

set -euo pipefail

json="$(niri msg -j outputs 2>/dev/null || true)"
if [[ -z "$json" ]]; then
  notify-send "Pantallas" "No se pudo consultar niri (¿sesión Wayland activa?)" -u critical 2>/dev/null || true
  exit 1
fi

internal="$(printf '%s' "$json" | jq -r 'keys[] | select(startswith("eDP"))' | head -n1)"
external="$(printf '%s' "$json" | jq -r 'keys[] | select(startswith("HDMI"))' | head -n1)"

has_external=false
[[ -n "${external:-}" && "$external" != "null" ]] && has_external=true

mode="${1:-}"

if [[ -z "$mode" ]]; then
  if ! $has_external; then
    notify-send "Pantallas" "No hay monitor HDMI conectado." 2>/dev/null || true
    exit 0
  fi

  choice="$(zenity --list \
    --title="Selector de pantallas" \
    --text="Elige cómo usar las pantallas (estilo Win+P):" \
    --column="Modo" --column="Descripción" \
    --width=460 --height=260 \
    "Solo laptop" "Usar solo la pantalla del portátil (apaga HDMI)" \
    "Solo HDMI"   "Usar solo el monitor/TV HDMI (apaga laptop)" \
    "Extender"    "Laptop a la izquierda, HDMI a la derecha" \
    2>/dev/null || true)"

  case "$choice" in
    "Solo laptop") mode=pc ;;
    "Solo HDMI")   mode=hdmi ;;
    "Extender")    mode=extend ;;
    "Duplicar")    mode=duplicate ;;
    *) exit 0 ;;
  esac
fi

case "$mode" in
  pc)
    if $has_external; then
      niri msg output "$external" off >/dev/null 2>&1 || true
    fi
    niri msg output "$internal" on >/dev/null 2>&1 || true
    niri msg output "$internal" position 0 0 >/dev/null 2>&1 || true
    notify-send "Pantallas" "Modo: solo laptop" 2>/dev/null || true
    ;;
  hdmi)
    if ! $has_external; then
      notify-send "Pantallas" "No hay monitor HDMI conectado." -u critical 2>/dev/null || true
      exit 1
    fi
    niri msg output "$internal" off >/dev/null 2>&1 || true
    niri msg output "$external" on >/dev/null 2>&1 || true
    niri msg output "$external" position 0 0 >/dev/null 2>&1 || true
    notify-send "Pantallas" "Modo: solo HDMI" 2>/dev/null || true
    ;;
  extend)
    if ! $has_external; then
      notify-send "Pantallas" "No hay monitor HDMI conectado." -u critical 2>/dev/null || true
      exit 1
    fi
    niri msg output "$internal" on >/dev/null 2>&1 || true
    niri msg output "$external" on >/dev/null 2>&1 || true
    niri msg output "$internal" position 0 0 >/dev/null 2>&1 || true
    niri msg output "$external" position 1920 0 >/dev/null 2>&1 || true
    notify-send "Pantallas" "Modo: extender (laptop + HDMI)" 2>/dev/null || true
    ;;
  *)
    echo "Modo desconocido: $mode" >&2
    exit 2
    ;;
esac