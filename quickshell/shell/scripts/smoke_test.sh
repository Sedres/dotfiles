#!/bin/sh
# Smoke test: qmllint + arranque de la shell.
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT" || exit 1

# 1. Lint
echo "== qmllint =="
errs=0
for f in $(find shell -name "*.qml"); do
  out=$(qmllint "$f" 2>&1)
  if [ -n "$out" ]; then echo "WARN: $f"; echo "$out"; errs=$((errs+1)); fi
done
echo "files with lint output: $errs"

# 2. Arranque
LOG=/tmp/quickshell-smoke.log
rm -f "$LOG"
qs -c shell >"$LOG" 2>&1 &
PID=$!
sleep 6
if kill -0 "$PID" 2>/dev/null; then
  echo "OK: shell arrancó y sigue viva (pid $PID)"
  kill "$PID" 2>/dev/null
  wait "$PID" 2>/dev/null
  exit 0
else
  echo "FAIL: la shell se cayó al arrancar"
  cat "$LOG"
  exit 1
fi
