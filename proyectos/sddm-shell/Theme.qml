import QtQuick

// Tokens del tema. Se leen de `configs/shell.conf`, que escribe `sincronizar.sh`
// copiando los valores vivos de la shell (acento, tinta, fondo, wallpaper), para
// que el login y el escritorio sean la misma paleta y no dos parecidas.
//
// ── CÓMO SE LEE LA CONFIG ────────────────────────────────────────────────────
//
// `[General]` es la RAÍZ de la config de SDDM: sus claves se leen SIN prefijo
// (`config.stringValue("accent")`), no con `General/accent`. No se deduce, se
// mide (ver la cabecera de `configs/shell.conf`).
//
// Se es un `QtObject` suelto y NO un singleton a propósito: un singleton obliga
// al motor a resolver el `qmldir` de la carpeta del tema, y eso depende de cómo
// se lance el greeter (enlace, copia, `QML2_IMPORT_PATH`). Si falla, el tema sale
// en blanco. Cada componente hace su copia con `Theme { id: theme }`: cuesta un
// objeto y no puede fallar.
QtObject {
    id: theme

    // Un string del conf, con las comillas exteriores quitadas (los conf suelen
    // escribir las rutas y los colores entrecomillados) y un valor de fábrica si
    // la clave está vacía o no existe.
    function _str(key, def) {
        var v = config.stringValue(key)
        if (v === undefined || v === null)
            return def
        v = v.trim()
        if (v.length >= 2 && v.charAt(0) === '"' && v.charAt(v.length - 1) === '"')
            v = v.slice(1, -1)
        return v === "" ? def : v
    }

    // Un entero del conf. `config.floatValue()` no existe en esta versión; los
    // decimales van como enteros y los divide quien los usa.
    //
    // Se lee con `stringValue`+`parseInt` y no con `intValue` para poder aceptar
    // un 0 (p. ej. `blur = 0` apaga el desenfoque); `intValue` no distingue un 0
    // de una clave ausente.
    function _int(key, def) {
        var raw = config.stringValue(key)
        if (raw === undefined || raw === null)
            return def
        raw = raw.trim()
        if (raw === "")
            return def
        var n = parseInt(raw, 10)
        return isNaN(n) ? def : n
    }

    // ── Color ────────────────────────────────────────────────────────────────
    // Los mismos de `Settings.qml` de la shell (los escribe `sincronizar.sh`).
    readonly property color background: _str("background", "#000000")
    readonly property color foreground: _str("foreground", "#d7e5e7")
    readonly property color accent: _str("accent", "#00daf0")
    readonly property color muted: _str("muted", "#869395")
    // El rojo de los avisos, el mismo de `Theme.danger` de la shell.
    readonly property color danger: "#ff8f8f"

    // ── Fondo ────────────────────────────────────────────────────────────────
    readonly property string wallpaper: _str("wallpaper", "")
    readonly property string wallpaperUrl: {
        if (wallpaper === "")
            return ""
        return wallpaper.indexOf("://") >= 0 ? wallpaper : "file://" + wallpaper
    }
    readonly property bool wallpaperCrop: _str("wallpaper-fill", "cover") !== "fit"
    // Velo oscuro sobre la foto, en %. El del lock es 22.
    readonly property int veil: _int("veil", 22)
    // Radio máximo del desenfoque. 64 es el tope que acepta `MultiEffect`.
    readonly property int blur: _int("blur", 64)

    // ── Forma ────────────────────────────────────────────────────────────────
    // El radio del panel y el margen interior, los del panel del island (28/34).
    readonly property int radius: _int("radius", 28)
    readonly property int margin: _int("margin", 34)

    // ── Arranque ─────────────────────────────────────────────────────────────
    // Duración, en ms, del fundido desde negro con que aparece el greeter (el
    // velo de `Main.qml`). 0 lo desactiva. `sincronizar.sh` NO escribe esta
    // clave: para otro valor, añade `intro-ms = 800` en `configs/shell.conf`.
    readonly property int introMs: _int("intro-ms", 700)

    // ── Tipografía ───────────────────────────────────────────────────────────
    // Solo Symbols Nerd Font: es del sistema (/usr/share/fonts) y el greeter
    // (usuario sddm) la ve. Phosphor-Bold vive en ~/.local/share/fonts del
    // usuario y el greeter la pintaría como hueco vacío — no usar aquí.
    readonly property string fontSymbols: "Symbols Nerd Font"

    // ── Ayudantes ────────────────────────────────────────────────────────────
    // El filo de silueta de la cápsula del island: el color base con su alfa.
    function silhouette(base, alpha) {
        return Qt.rgba(base.r, base.g, base.b, alpha === undefined ? 0.14 : alpha)
    }

    // El radio de una píldora de alto `h`.
    function pill(h) {
        return h / 2
    }
}
