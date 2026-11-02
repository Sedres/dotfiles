pragma Singleton

import Quickshell
import QtQuick

import qs.services

// Calculadora del island (Mod+Shift+C).
//  - Se abre/cierra por IPC (niri llama a Calculator.toggle()).
//  - Compite con el resto de superficies con "lo último gana" (Surfaces.open).
//  - No se cierra sola: queda abierta hasta clic fuera (PanelCatcher), Escape,
//    volver a pulsar el atajo o que llegue otra superficie/OSD/notificación.
Singleton {
  id: root

  property bool menuActive: false
  readonly property bool isOpen: menuActive

  // ── Estado de la expresión ────────────────────────────────────────────────
  // La expresión se construye carácter a carácter (igual que una calculadora
  // normal). Se guarda en memoria mientras el panel está abierto/cerrado
  // dentro de la sesión (no se persiste a settings a propósito, es volátil).
  property string expr: "0"
  property bool justEvaluated: false
  // La expresión que dio el resultado en pantalla (p.ej. "2+3 ="): el display
  // la enseña en pequeño encima del resultado. Se borra al empezar otra cuenta.
  property string lastExpr: ""

  // ── Abrir / cerrar ─────────────────────────────────────────────────────────
  function open(): void {
    // "Lo último gana" (services/Surfaces.qml): descarta OSD/banner/superficies
    // abiertas y abre la calculadora después, nunca antes.
    Surfaces.open("calc")
    root.menuActive = true
    // Cuando se abre desde cero, deja el display limpio y listo para escribir
    if (root.expr === "0" || root.expr === "Error")
      root.clear()
    root.justEvaluated = false
    // El foco del teclado lo toma CalcPanel al volverse visible
  }

  function close(): void {
    root.menuActive = false
    root.justEvaluated = false
  }

  function toggle(): void {
    if (root.menuActive) root.close()
    else root.open()
  }

  // ── Operaciones sobre la expresión ────────────────────────────────────────
  function clear(): void {
    root.expr = "0"
    root.justEvaluated = false
    root.lastExpr = ""
  }

  function backspace(): void {
    if (root.justEvaluated) {
      root.expr = "0"
      root.justEvaluated = false
      root.lastExpr = ""
      return
    }
    if (root.expr.length <= 1 || root.expr === "Error") {
      root.expr = "0"
      return
    }
    root.expr = root.expr.substring(0, root.expr.length - 1)
  }

  // Añade un dígito o punto, respetando que tras evaluar empiece una nueva
  // expresión con lo que escribes.
  function appendDigit(d: string): void {
    if (root.justEvaluated) {
      // Tras =, el siguiente dígito/punto empieza una nueva entrada
      root.expr = (d === ".") ? "0." : d
      root.justEvaluated = false
      root.lastExpr = ""
      return
    }
    if (root.expr === "Error") {
      root.expr = (d === ".") ? "0." : d
      root.lastExpr = ""
      return
    }
    if (root.expr === "0" && d !== ".") {
      root.expr = d
      return
    }
    if (d === ".") {
      // Evita dos puntos en el número EN CURSO (tras el último operador),
      // no en toda la expresión: "1.5+2.3" tiene dos puntos y es válido.
      var tail = root.expr
      var cut = Math.max(tail.lastIndexOf("+"), tail.lastIndexOf("-"),
        tail.lastIndexOf("*"), tail.lastIndexOf("/"))
      var cur = cut >= 0 ? tail.substring(cut + 1) : tail
      if (cur.indexOf(".") >= 0 || cur === "")
        return
      if (cur === "-") {
        root.expr += "0."
        return
      }
    }
    root.expr += d
  }

  // Añade operador (+ - * /). Tras evaluar, continúa con el resultado.
  function appendOp(op: string): void {
    if (root.expr === "Error") {
      root.expr = "0"
      root.justEvaluated = false
      root.lastExpr = ""
      return
    }
    if (root.justEvaluated) {
      root.justEvaluated = false
      root.lastExpr = ""
      // Continúa operando con el resultado mostrado
      root.expr += op
      return
    }
    // Si acaba en operador, lo sustituye por el nuevo
    var last = root.expr.charAt(root.expr.length - 1)
    if (last === "+" || last === "-" || last === "*" || last === "/") {
      root.expr = root.expr.substring(0, root.expr.length - 1) + op
      return
    }
    root.expr += op
  }

  // Evaluación sin `eval` ni `Function`: QML no garantiza el constructor
  // `Function` y una expresión numérica no lo necesita. Tokeniza números y
  // operadores y aplica precedencia (* y / antes que + y -), con unaria
  // negativa ("-5+3", "4*-2"). División por cero o forma rara = "Error".
  function equals(): void {
    if (root.expr === "Error" || root.expr === "") {
      root.clear()
      return
    }
    var s = root.expr.replace(/×/g, "*").replace(/÷/g, "/").replace(/\s+/g, "")
    if (!/^[0-9+\-*/.]+$/.test(s) || s === "") {
      root.expr = "Error"
      root.justEvaluated = true
      return
    }
    // Tokeniza: números (con punto y signo unario) y operadores binarios.
    var nums = []
    var ops = []
    var i = 0
    var expectNum = true
    while (i < s.length) {
      var ch = s.charAt(i)
      if (expectNum && (ch === "+" || ch === "-")) {
        // Signo unario delante del número (solo uno: "--5" no se acepta).
        var sign = ch
        i++
        if (i >= s.length) {
          root.expr = "Error"
          root.justEvaluated = true
          return
        }
        ch = s.charAt(i)
        var numS = ""
        var dots = 0
        while (i < s.length && ((s.charAt(i) >= "0" && s.charAt(i) <= "9") || s.charAt(i) === ".")) {
          if (s.charAt(i) === ".") {
            dots++
            if (dots > 1) {
              root.expr = "Error"
              root.justEvaluated = true
              return
            }
          }
          numS += s.charAt(i)
          i++
        }
        if (numS === "" || numS === ".") {
          root.expr = "Error"
          root.justEvaluated = true
          return
        }
        nums.push(sign === "-" ? -parseFloat(numS) : parseFloat(numS))
        expectNum = false
      } else if ((ch >= "0" && ch <= "9") || ch === ".") {
        var numP = ""
        var dd = 0
        while (i < s.length && ((s.charAt(i) >= "0" && s.charAt(i) <= "9") || s.charAt(i) === ".")) {
          if (s.charAt(i) === ".") {
            dd++
            if (dd > 1) {
              root.expr = "Error"
              root.justEvaluated = true
              return
            }
          }
          numP += s.charAt(i)
          i++
        }
        if (numP === "" || numP === ".") {
          root.expr = "Error"
          root.justEvaluated = true
          return
        }
        nums.push(parseFloat(numP))
        expectNum = false
      } else if (!expectNum && (ch === "+" || ch === "-" || ch === "*" || ch === "/")) {
        ops.push(ch)
        i++
        expectNum = true
      } else {
        root.expr = "Error"
        root.justEvaluated = true
        return
      }
    }
    if (expectNum || nums.length === 0 || ops.length !== nums.length - 1) {
      root.expr = "Error"
      root.justEvaluated = true
      return
    }
    // Primera pasada: * y /.
    var n2 = [nums[0]]
    var o2 = []
    for (var k = 0; k < ops.length; k++) {
      if (ops[k] === "*" || ops[k] === "/") {
        var a = n2.pop()
        var b = nums[k + 1]
        if (ops[k] === "/" && b === 0) {
          root.expr = "Error"
          root.justEvaluated = true
          return
        }
        n2.push(ops[k] === "*" ? a * b : a / b)
      } else {
        o2.push(ops[k])
        n2.push(nums[k + 1])
      }
    }
    // Segunda pasada: + y -.
    var res = n2[0]
    for (var j = 0; j < o2.length; j++)
      res = o2[j] === "+" ? res + n2[j + 1] : res - n2[j + 1]
    if (typeof res !== "number" || isNaN(res) || !isFinite(res)) {
      root.expr = "Error"
      root.lastExpr = ""
    } else {
      // Redondea el ruido de coma flotante (0.1+0.2) y quita ".0".
      var r = Math.round(res * 1e10) / 1e10
      root.lastExpr = s + " ="
      root.expr = String(r)
    }
    root.justEvaluated = true
  }
}
