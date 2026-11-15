#!/bin/sh
# Toggles niri animations for gaming mode.
# Usage: toggle_gaming_mode.sh on|off
MODE="$1"
FILE="${NIRI_ANIMATIONS_FILE:-$HOME/.config/niri/conf.d/animations.kdl}"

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

niri msg action load-config-file 2>/dev/null