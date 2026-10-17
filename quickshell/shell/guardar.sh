#!/usr/bin/env bash
#
# guardar.sh - Guarda todos los cambios de la configuración de Quickshell
#
# Uso:
#   ./guardar.sh                    -> commit automático con fecha y hora
#   ./guardar.sh "Descripción"      -> commit con tu descripción + fecha
#
# También sube los cambios al backup remoto si está configurado (git push).
set -euo pipefail

cd "$(dirname "$0")"

if [[ ! -d .git ]]; then
    echo "Error: no hay repositorio git en esta carpeta" >&2
    exit 1
fi

# Comprobar si hay algo que guardar.
# `git status --porcelain` y no `git diff --quiet && git diff --cached --quiet`:
# los dos diff SÓLO miran ficheros ya rastreados. Un services/Foo.qml nuevo o un
# scripts/bar.sh nuevo dan "todo al día" y el script sale sin commitear, que es
# justo la forma de perder trabajo. --porcelain incluye los ?? (sin rastrear).
if [[ -z "$(git status --porcelain)" ]]; then
    echo "No hay cambios que guardar. Todo está al día."
    exit 0
fi

FECHA=$(date '+%Y-%m-%d %H:%M:%S')

if [[ $# -ge 1 ]]; then
    MENSAJE="$* (${FECHA})"
else
    MENSAJE="Guardado automático ${FECHA}"
fi

git add -A
git commit -m "$MENSAJE"
echo "✔ Cambios guardados:"
git log --oneline -1

# Push al remoto si existe (no es error si no hay remoto)
if git remote | grep -q .; then
    if git push -q 2>/dev/null; then
        echo "✔ Copia subida al backup remoto"
    else
        echo "⚠  No se pudo subir al remoto (revisa conexión o credenciales). Tus cambios están seguros en local."
    fi
fi