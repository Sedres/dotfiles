#!/usr/bin/env bash
# Asistente para clonar e instalar una configuración privada de GitHub.
# Lánzalo con Mod+Shift+G desde niri, o a mano: ~/.local/bin/setup-github.sh
set -uo pipefail

msg()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m  ✓ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }
err()  { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; }

pause() { read -rp "Pulsa Enter para continuar..." _ || true; }

# ---------------------------------------------------------------- dependencias
msg "Comprobando dependencias (git, openssh, github-cli)"
faltan=()
for p in git openssh github-cli; do
    pacman -Q "$p" &>/dev/null || faltan+=("$p")
done
if ((${#faltan[@]})); then
    echo "Faltan: ${faltan[*]}"
    sudo pacman -S --needed "${faltan[@]}" || { err "No se pudieron instalar las dependencias"; pause; exit 1; }
fi
ok "git $(git --version | awk '{print $3}')  |  $(gh --version | head -1)"

# ---------------------------------------------------------------- autenticación
msg "Comprobando sesión de GitHub"
if gh auth status &>/dev/null; then
    ok "Ya autenticado como $(gh api user --jq .login 2>/dev/null || echo '?')"
else
    echo "Se abrirá el flujo de dispositivo: copia el código de un solo uso y pégalo"
    echo "en https://github.com/login/device desde el móvil u otro equipo."
    gh auth login --hostname github.com --web --git-protocol ssh --scopes repo,read:org \
        || { err "Login cancelado o fallido"; pause; exit 1; }
fi

# ---------------------------------------------------------------- clonado
msg "Repositorio a clonar"
read -rp "  usuario/repo o URL completa: " repo
[[ -z "${repo// /}" ]] && { err "No has indicado repositorio"; pause; exit 1; }

dest="$HOME/Proyectos"
mkdir -p "$dest"
name="$(basename "${repo%.git}")"
name="${name##*/}"

if [[ -d "$dest/$name/.git" ]]; then
    warn "$dest/$name ya existe, actualizando en vez de clonar"
    git -C "$dest/$name" pull --ff-only || true
else
    ( cd "$dest" && gh repo clone "$repo" ) || { err "No se pudo clonar $repo"; pause; exit 1; }
fi
cd "$dest/$name" || exit 1
ok "Repo en $dest/$name"

# ---------------------------------------------------------------- instalador
msg "Buscando instalador en el repo"
shopt -s nullglob
candidatos=()
for f in install.sh bootstrap.sh setup.sh install bootstrap Makefile justfile flake.nix; do
    [[ -f "$f" ]] && candidatos+=("$f")
done

if ((${#candidatos[@]} == 0)); then
    warn "No hay instalador reconocible."
    echo "Contenido del repo:"
    ls -A --group-directories-first
    echo
    echo "Revisa el README y dime qué quieres que instale; no voy a copiar nada a ciegas."
    pause
    exit 0
fi

echo "Encontrado(s): ${candidatos[*]}"
echo
echo "----- primeras líneas de ${candidatos[0]} -----"
head -n 40 "${candidatos[0]}"
echo "------------------------------------------------"
echo
warn "Esto puede sobrescribir archivos de tu HOME."
read -rp "¿Ejecutar '${candidatos[0]}'? [s/N] " resp
if [[ ! "$resp" =~ ^[sSyY]$ ]]; then
    echo "No se ha ejecutado nada. El repo queda en $dest/$name para revisarlo."
    pause
    exit 0
fi

case "${candidatos[0]}" in
    *.sh|install|bootstrap) bash "${candidatos[0]}" ;;
    Makefile)               make ;;
    justfile)               just ;;
    flake.nix)              nix run .#install || nix develop -c true ;;
esac

msg "Terminado"
echo "Repo: $dest/$name"
pause
