.pragma library

// Escapado para `sh -c`, en un solo sitio.
//
// Todo lo que la shell pasa a `sh -c` (rutas de settings, listas ffmpeg,
// directorios de .desktop) sale por aquí: valor entre comillas simples,
// cerrando y reabriendo la comilla si el propio valor trae una (`'\''`).
// Tres copias de esta línea vivían en Wallpapers/Record/Launcher; dos que
// divergieran serían un bug de inyección esperando el apóstrofe de turno
// (`~/Mis Vídeos` ya reventó un `mkdir` una vez).
function shq(v) {
  return "'" + String(v === undefined || v === null ? "" : v).replace(/'/g, "'\\''") + "'"
}
