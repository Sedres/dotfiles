#!/bin/sh
# Gaming mode: apaga animaciones y blur del compositor.
# Usage: toggle_gaming_mode.sh on|off
MODE="$1"
FILE="${NIRI_ANIMATIONS_FILE:-$HOME/.config/niri/conf.d/animations.kdl}"
SETTER="$HOME/.config/quickshell/settings-panel/scripts/niri-set.py"
NIRI_CFG="$HOME/.config/niri"

case "$MODE" in
  on|off) ;;
  *) echo "uso: toggle_gaming_mode.sh on|off" >&2; exit 1 ;;
esac

if [ "$MODE" = "on" ]; then
    cat > "$FILE" <<'EOF'
// ============================================================================
//  ANIMACIONES (animations) — MODO JUEGO (desactivadas)
// ============================================================================

animations {
    off
}
EOF
else
    cat > "$FILE" <<'EOF'
// ============================================================================
//  ANIMACIONES (animations)
// ============================================================================

animations {
    // off

    window-open {
        duration-ms 100
        curve "linear"
    }

    window-close {
        duration-ms 100
        curve "linear"
    }
}
EOF
fi

# Blur del compositor: solo en ejecucion real (no en tests aislados).
if [ -z "${NIRI_ANIMATIONS_FILE:-}" ]; then
    if [ "$MODE" = "on" ]; then
        python3 "$SETTER" "$NIRI_CFG" startup.kdl _ blur passes 0 >/dev/null 2>&1 || true
    else
        python3 "$SETTER" "$NIRI_CFG" startup.kdl _ blur passes 3 >/dev/null 2>&1 || true
    fi
fi

niri msg action load-config-file 2>/dev/null