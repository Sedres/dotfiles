.pragma library

// Codificador base64 mínimo, suficiente para guardar el JSON de configuración
// y las rutas de los trozos de grabación sin problemas de comillas al pasarlo
// por la shell.
//
// ENCODE UTF-8 DE VERDAD, y no un byte por carácter. La versión anterior hacía
// `charCodeAt(i) & 0xff`, o sea un byte por unidad UTF-16 truncada: eso solo
// funciona con ASCII. Con un acento, "í" (U+00ED) salía como el byte 0xED, que
// NO es su UTF-8 (0xC3 0xAD), así que al decodificar salía un carácter roto en
// vez de la letra. Se notó con la carpeta de vídeo del usuario, "Vídeos": la
// lista de trozos que ffmpeg tenía que leer llegaba con la ruta corrupta y el
// pegado fallaba. Cualquier ajuste con acento (un fondo de pantalla, un
// directorio) se guardaba igual de roto.

var B64CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

function encode(input) {
  // Texto -> bytes UTF-8. Se pasan por un array de números y no con
  // fromCharCode por lotes porque el resultado intermedio lleva bytes > 127, que
  // no caben bien en una cadena si no es binaria.
  var bytes = []
  for (var i = 0; i < input.length; ++i) {
    var c = input.charCodeAt(i)
    if (c < 0x80) {
      bytes.push(c)
    } else if (c < 0x800) {
      bytes.push(0xc0 | (c >> 6), 0x80 | (c & 0x3f))
    } else if (c >= 0xd800 && c <= 0xdbff && i + 1 < input.length
               && input.charCodeAt(i + 1) >= 0xdc00
               && input.charCodeAt(i + 1) <= 0xdfff) {
      // Par surrogado: un punto de 4 bytes. Sin esto, un emoji (o cualquier
      // carácter fuera del BMP) salía corrupto igual que un acento.
      var lo = input.charCodeAt(i + 1)
      var cp = 0x10000 + ((c - 0xd800) << 10) + (lo - 0xdc00)
      bytes.push(0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f),
        0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f))
      ++i
    } else {
      bytes.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 0x3f), 0x80 | (c & 0x3f))
    }
  }

  var str = ""
  for (var k = 0; k < bytes.length; ++k)
    str += String.fromCharCode(bytes[k])

  var output = ""
  var chr1, chr2, chr3, enc1, enc2, enc3, enc4
  var j = 0

  while (j < str.length) {
    chr1 = str.charCodeAt(j++)
    chr2 = str.charCodeAt(j++)
    chr3 = str.charCodeAt(j++)

    enc1 = chr1 >> 2
    enc2 = ((chr1 & 3) << 4) | (chr2 >> 4)
    enc3 = ((chr2 & 15) << 2) | (chr3 >> 6)
    enc4 = chr3 & 63

    if (isNaN(chr2)) {
      enc3 = 64
      enc4 = 64
    } else if (isNaN(chr3)) {
      enc4 = 64
    }

    output += B64CHARS.charAt(enc1)
           +  B64CHARS.charAt(enc2)
           +  B64CHARS.charAt(enc3)
           +  B64CHARS.charAt(enc4)
  }

  return output
}