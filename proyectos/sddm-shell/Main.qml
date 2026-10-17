import QtQuick
import QtQuick.Window
import QtQuick.Effects
import QtQml

// La escena del greeter de SDDM, con el MISMO lenguaje que la pantalla de bloqueo
// de la shell (`components/island/LockSurface.qml`):
//
//   · fondo = tu foto borrosa + velo oscuro (Backdrop.qml);
//   · panel = rectángulo APAISADO negro, filo de silueta a 1px y radio 28,
//     centrado, con dos columnas separadas por un filo vertical;
//   · a la izquierda la identidad (avatar / saludo / reloj / fecha);
//   · a la derecha la autenticación (contraseña / error / sesión / energía);
//   · el panel NACE de un cuadrado en el centro y se despliega, igual que el lock.
//   · el ARRANQUE es un velo negro que se funde mientras el panel brota: al no
//     haber Plymouth, la "animación de arranque" vive aquí, ya con X en pie, sin
//     el corte que dejaba el relevo Plymouth→SDDM.
//
// Aquí está lo que no es pintar: leer los modelos de SDDM, decidir a quién y con
// qué sesión se entra, y llevar el estado de la autenticación.
//
// ── LOS ROLES DE LOS MODELOS ─────────────────────────────────────────────────
//
// Los números salen de `UserModel` y `SessionModel` y no de la cuenta:
//
//   UserModel    257 login · 258 nombre real · 259 home · 260 avatar · 261 clave
//   SessionModel 257 directorio · 258 fichero · 259 índice · 260 nombre
//                261 ExecLine · 262 descripción
//
// `sessionModel` y `userModel` no exponen sus `enum` en QML (`*Role` da "is not
// defined"), así que no hay forma de escribir el nombre: van a pelo. Y `data()`
// toma un `QModelIndex`, no un entero de fila.
FocusScope {
    id: root

    Theme { id: theme }

    // ── Roles ────────────────────────────────────────────────────────────────
    readonly property int userLoginRole: 257
    readonly property int userRealNameRole: 258
    readonly property int userIconRole: 260
    readonly property int userNeedsPasswordRole: 261
    readonly property int sessionNameRole: 260
    readonly property int sessionCommentRole: 262

    // ── Estado ────────────────────────────────────────────────────────────────
    property var users: []
    property var sessions: []
    property int userIndex: userModel && userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: sessionModel && sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0

    property bool busy: false
    property string errorText: ""

    // El reloj. `SystemClock` es de Quickshell; aquí un `Timer` normal.
    property date now: new Date()

    readonly property var user: (userIndex >= 0 && userIndex < users.length) ? users[userIndex] : null
    readonly property bool manyUsers: users.length > 1
    readonly property bool canPower: sddm && (sddm.canPowerOff || sddm.canReboot
                                              || sddm.canSuspend || sddm.canHibernate)

    // ── Geometría del panel (idéntica al lock) ────────────────────────────────
    readonly property real startSize: 132
    readonly property real startRadius: startSize / 4
    readonly property real panelW: Math.min(720, Math.max(420, root.width - 160))
    readonly property real panelH: 300
    readonly property real panelRadius: 28

    // ── Textos ────────────────────────────────────────────────────────────────
    readonly property string time: Qt.formatTime(root.now, "hh:mm")
    readonly property string dateText:
        Qt.formatDate(root.now, Qt.locale().dateFormat(Locale.LongFormat))

    readonly property string greeting: {
        var h = root.now.getHours()
        if (h < 6) return "Buenas noches"
        if (h < 13) return "Buenos días"
        if (h < 20) return "Buenas tardes"
        return "Buenas noches"
    }

    readonly property string displayName: {
        var u = root.user
        if (!u) return ""
        return u.realName !== "" ? u.realName : u.login
    }

    readonly property string initial: {
        var n = root.displayName
        return n !== "" ? n.charAt(0).toUpperCase() : "?"
    }

    // La foto del usuario como URL. `userModel` entrega una ruta del sistema
    // (`/home/sedres/.face.icon`); si ya viniera con esquema, no la duplicamos.
    function iconUrl(p) {
        if (!p)
            return ""
        return String(p).indexOf("://") >= 0 ? String(p) : "file://" + p
    }

    readonly property string sessionLabel: {
        var s = root.sessions[root.sessionIndex]
        if (!s) return ""
        return s.name !== "" ? s.name : s.comment
    }

    // Las acciones de energía disponibles. Mismo orden y mismos glifos que el
    // lock (Phosphor/FA): apagar (rojo), reiniciar y suspender.
    readonly property var powerActions: {
        var a = []
        if (!sddm) return a
        if (sddm.canPowerOff) a.push({ action: "poweroff", glyph: String.fromCodePoint(0xF011), destructive: true })
        if (sddm.canReboot) a.push({ action: "reboot", glyph: String.fromCodePoint(0xF021), destructive: false })   // fa-arrows-rotate (F2F1 era fa-rotate, otro icono, y además fuera de Symbols)
        if (sddm.canSuspend) a.push({ action: "suspend", glyph: String.fromCodePoint(0xF186), destructive: false })
        else if (sddm.canHibernate) a.push({ action: "hibernate", glyph: String.fromCodePoint(0xF186), destructive: false })
        return a
    }

    // ── Arranque ──────────────────────────────────────────────────────────────
    property bool started: false
    property bool contentIn: false

    Component.onCompleted: root._readModels()

    // La entrada no arranca hasta tener tamaño real (el anclaje al centro tiene
    // que ser correcto), igual que en el lock.
    Timer {
        interval: 60
        running: !root.started && root.width > 400 && root.height > 300
        onTriggered: root.start()
    }

    // Red de seguridad: si por lo que sea no se alcanza el tamaño mínimo (una
    // ventana diminuta, un test raro), arrancamos igual a los 1,5 s. Sin esto, el
    // velo negro de arranque se quedaría tapando la pantalla para siempre.
    Timer {
        interval: 1500
        running: !root.started
        onTriggered: root.start()
    }

    function start() {
        if (root.started) return
        root.started = true
        enterAnim.restart()
        growTimer.restart()
        // El velo negro se funde a la vez que el panel brota (ver introAnim).
        introAnim.restart()
    }

    function grow() {
        root.contentIn = true
        growAnim.restart()
        pin.forceActiveFocus()
    }

    // ── Los modelos ───────────────────────────────────────────────────────────
    function _readModels() {
        var us = []
        if (userModel) {
            for (var i = 0; i < userModel.rowCount(); ++i) {
                var idx = userModel.index(i, 0)
                us.push({
                    login: String(userModel.data(idx, root.userLoginRole) || ""),
                    realName: String(userModel.data(idx, root.userRealNameRole) || ""),
                    icon: String(userModel.data(idx, root.userIconRole) || ""),
                    needsPassword: userModel.data(idx, root.userNeedsPasswordRole) !== false
                })
            }
        }
        root.users = us

        var ss = []
        if (sessionModel) {
            for (var j = 0; j < sessionModel.rowCount(); ++j) {
                var sidx = sessionModel.index(j, 0)
                ss.push({
                    name: String(sessionModel.data(sidx, root.sessionNameRole) || ""),
                    comment: String(sessionModel.data(sidx, root.sessionCommentRole) || "")
                })
            }
        }
        root.sessions = ss
    }

    function cycleSession() {
        if (root.sessions.length < 2) return
        root.sessionIndex = (root.sessionIndex + 1) % root.sessions.length
        root.errorText = ""
    }

    // ── Autenticación ─────────────────────────────────────────────────────────
    function submit() {
        if (root.busy || !root.user) return
        if (root.user.needsPassword !== false && pin.text === "") {
            pin.forceActiveFocus()
            return
        }
        var pw = root.user.needsPassword === false ? "" : pin.text
        pin.text = ""
        root._send(root.user.login, pw)
    }

    function _send(login, password) {
        root.busy = true
        root.errorText = ""
        sddm.login(login, password, root.sessionIndex)
        watchdog.restart()
    }

    function _fail(msg) {
        root.busy = false
        root.errorText = msg
        pin.text = ""
        shakeAnim.restart()
        pin.forceActiveFocus()
    }

    function power(action) {
        if (!sddm) return
        if (action === "suspend") sddm.suspend()
        else if (action === "hibernate") sddm.hibernate()
        else if (action === "reboot") sddm.reboot()
        else if (action === "poweroff") sddm.powerOff()
    }

    Connections {
        target: sddm
        // `loginFailed` es la señal que emite el greeter cuando el sddm-helper
        // rechaza las credenciales. Sin ella, el watchdog es lo único que saca
        // del estado de "enviando".
        function onLoginFailed() { root._fail("Contraseña incorrecta") }
    }

    // El watchdog: una señal que no llega deja el botón apagado para siempre.
    Timer {
        id: watchdog
        interval: 12000
        onTriggered: if (root.busy) root._fail("No se pudo iniciar la sesión")
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root.now = new Date()
    }

    // ── Fondo ─────────────────────────────────────────────────────────────────
    Backdrop {
        anchors.fill: parent
    }

    // Clic en cualquier sitio (fuera de los botones): al campo de contraseña.
    MouseArea {
        anchors.fill: parent
        onClicked: pin.forceActiveFocus()
    }

    // ── El panel que sale del medio ───────────────────────────────────────────
    Item {
        id: lockContent
        anchors.centerIn: parent
        implicitWidth: root.startSize
        implicitHeight: root.startSize
        width: implicitWidth
        height: implicitHeight
        scale: 0
        opacity: 0

        Rectangle {
            id: lockBg
            anchors.fill: parent
            radius: root.startRadius
            color: theme.background
            border.color: root.contentIn ? theme.silhouette(theme.foreground) : Qt.alpha(theme.accent, 0.5)
            border.width: root.contentIn ? 1 : 1.5
            Behavior on border.color { ColorAnimation { duration: 220 } }
            Behavior on border.width { NumberAnimation { duration: 220 } }
        }

        Item {
            id: clipBox
            anchors.fill: parent
            clip: true

            Item {
                id: content
                anchors.centerIn: parent
                width: root.panelW
                height: root.panelH
                opacity: root.contentIn ? 1 : 0
                scale: root.contentIn ? 1 : 0.99
                Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

                // ── Columna izquierda: identidad ──────────────────────────────
                Column {
                    id: leftCol
                    anchors.left: parent.left
                    anchors.leftMargin: theme.margin
                    anchors.right: sep.left
                    anchors.rightMargin: 26
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    // Avatares. Con una sola cuenta es un círculo grande con la
                    // inicial; con varias, una fila para elegir.
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10

                        Repeater {
                            model: root.users.length > 0 ? root.users : [{ login: "", realName: "" }]

                            delegate: Item {
                                width: root.manyUsers ? 40 : 52
                                height: width

                                // Anillo/fondo de acento. Con una sola cuenta es
                                // el del lock (0.18 / 0.45); con varias, el
                                // elegido se enciende para distinguirse.
                                Rectangle {
                                    anchors.fill: parent
                                    radius: width / 2
                                    color: (root.manyUsers && index === root.userIndex)
                                        ? Qt.alpha(theme.accent, 0.28)
                                        : Qt.alpha(theme.accent, root.manyUsers ? 0.14 : 0.18)
                                    border.color: (root.manyUsers && index === root.userIndex)
                                        ? Qt.alpha(theme.accent, 0.7)
                                        : Qt.alpha(theme.accent, root.manyUsers ? 0.4 : 0.45)
                                    border.width: (root.manyUsers && index === root.userIndex) ? 1.5 : 1
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Behavior on border.color { ColorAnimation { duration: 140 } }
                                }

                                // La foto. Va recortada en círculo con una
                                // máscara (el `clip` de un rectángulo no redondea
                                // las esquinas). Si no hay foto, queda oculta y se
                                // ve la inicial.
                                Image {
                                    id: face
                                    anchors.fill: parent
                                    source: root.iconUrl(modelData.icon)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    smooth: true
                                    mipmap: true
                                    visible: false
                                }
                                Item {
                                    id: faceMask
                                    anchors.fill: parent
                                    visible: false
                                    layer.enabled: true
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        color: "white"
                                    }
                                }
                                MultiEffect {
                                    anchors.fill: parent
                                    source: face
                                    maskEnabled: true
                                    maskSource: faceMask
                                    visible: face.status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: face.status !== Image.Ready
                                    text: {
                                        var n = modelData.realName !== "" ? modelData.realName : modelData.login
                                        return n !== "" ? n.charAt(0).toUpperCase() : "?"
                                    }
                                    font.pixelSize: root.manyUsers ? 16 : 22
                                    font.weight: Font.DemiBold
                                    color: theme.accent
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: root.manyUsers
                                    cursorShape: root.manyUsers ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        root.userIndex = index
                                        root.errorText = ""
                                        pin.text = ""
                                        pin.forceActiveFocus()
                                    }
                                }
                            }
                        }
                    }

                    // Saludo + cuenta
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: root.greeting + (root.displayName !== "" ? ", " + root.displayName : "")
                        font.pixelSize: 13
                        color: theme.muted
                        textFormat: Text.PlainText
                    }

                    // Hora
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.time
                        font.pixelSize: 62
                        font.weight: Font.Light
                        color: theme.foreground
                        textFormat: Text.PlainText
                    }

                    // Fecha
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.dateText
                        font.pixelSize: 14
                        font.capitalization: Font.AllUppercase
                        color: theme.accent
                        textFormat: Text.PlainText
                    }
                }

                // Filo vertical que separa identidad y autenticación.
                Rectangle {
                    id: sep
                    anchors.right: rightCol.left
                    anchors.rightMargin: 26
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: parent.height - 76
                    color: theme.silhouette(theme.foreground)
                }

                // ── Columna derecha: autenticación ────────────────────────────
                Column {
                    id: rightCol
                    anchors.right: parent.right
                    anchors.rightMargin: theme.margin
                    anchors.verticalCenter: parent.verticalCenter
                    width: 300
                    spacing: 14

                    // Etiqueta de la sección (como las cabeceras del island).
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: (root.user && root.user.needsPassword === false)
                            ? "Pulsa entrar para continuar"
                            : "Introduce tu contraseña"
                        font.pixelSize: 12
                        color: Qt.alpha(theme.muted, 0.9)
                        textFormat: Text.PlainText
                    }

                    // Contraseña (acción principal)
                    Item {
                        id: pinRow
                        width: parent.width
                        height: 54
                        property real shake: 0

                        Rectangle {
                            id: pinBox
                            anchors.fill: parent
                            transform: Translate { x: pinRow.shake }
                            radius: theme.pill(height)
                            color: pin.activeFocus ? Qt.alpha(theme.accent, 0.16) : Qt.alpha(theme.foreground, 0.07)
                            border.color: pin.activeFocus ? Qt.alpha(theme.accent, 0.9) : Qt.alpha(theme.foreground, 0.28)
                            border.width: pin.activeFocus ? 1.5 : 1
                            Behavior on color { ColorAnimation { duration: 160 } }
                            Behavior on border.color { ColorAnimation { duration: 140 } }
                            Behavior on border.width { NumberAnimation { duration: 140 } }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 18
                                anchors.verticalCenter: parent.verticalCenter
                                text: String.fromCodePoint(0xF023)   // fa-lock
                                font.family: theme.fontSymbols
                                font.pixelSize: 15
                                color: pin.activeFocus ? Qt.alpha(theme.accent, 0.9) : Qt.alpha(theme.muted, 0.9)
                                Behavior on color { ColorAnimation { duration: 140 } }
                                textFormat: Text.PlainText
                            }

                            TextInput {
                                id: pin
                                anchors.left: parent.left
                                anchors.leftMargin: 46
                                anchors.right: goBtn.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                passwordMaskDelay: 0
                                font.pixelSize: 15
                                color: theme.foreground
                                cursorVisible: activeFocus
                                selectionColor: Qt.alpha(theme.accent, 0.5)
                                selectedTextColor: theme.foreground
                                selectByMouse: true
                                clip: true
                                onAccepted: root.submit()
                                Keys.onEscapePressed: (e) => { e.accepted = true; pin.text = "" }
                            }

                            Text {
                                anchors.left: pin.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "••••••••"
                                font.pixelSize: 15
                                color: Qt.alpha(theme.muted, 0.5)
                                visible: pin.text === ""
                                textFormat: Text.PlainText
                            }

                            Rectangle {
                                id: goBtn
                                width: 38
                                height: 38
                                radius: 19
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                color: goHover.containsMouse || goHover.containsPress
                                    ? Qt.alpha(theme.accent, 0.38) : Qt.alpha(theme.accent, 0.2)
                                border.color: Qt.alpha(theme.accent, 0.5)
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    // fa-check (0xF00C) con Symbols Nerd Font y NO ph-check
                                    // con Phosphor: Phosphor-Bold vive en ~/.local/share/fonts
                                    // del usuario y el greeter (usuario sddm) no la ve — el
                                    // botón salía con el glifo roto. Symbols sí es del
                                    // sistema (/usr/share/fonts) y trae el check (f000-f385).
                                    text: root.busy ? "…" : String.fromCodePoint(0xF00C)   // fa-check
                                    font.family: theme.fontSymbols
                                    font.pixelSize: 15
                                    color: theme.accent
                                    textFormat: Text.PlainText
                                }
                                MouseArea {
                                    id: goHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.submit()
                                }
                            }
                        }

                        SequentialAnimation {
                            id: shakeAnim
                            NumberAnimation { target: pinRow; property: "shake"; to: -9; duration: 45 }
                            NumberAnimation { target: pinRow; property: "shake"; to: 8; duration: 60 }
                            NumberAnimation { target: pinRow; property: "shake"; to: -6; duration: 60 }
                            NumberAnimation { target: pinRow; property: "shake"; to: 5; duration: 60 }
                            NumberAnimation { target: pinRow; property: "shake"; to: 0; duration: 60 }
                        }
                    }

                    // Error de autenticación
                    Text {
                        width: parent.width
                        height: 16
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: root.errorText
                        font.pixelSize: 12
                        color: theme.danger
                        visible: root.errorText !== ""
                        textFormat: Text.PlainText
                    }

                    // Sesión (píldora; clic para cambiar si hay más de una)
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: sessionText.width + 28
                        height: 30
                        radius: theme.pill(height)
                        visible: root.sessions.length > 0
                        color: sessionHover.containsMouse
                            ? Qt.alpha(theme.foreground, 0.1) : Qt.alpha(theme.foreground, 0.06)
                        border.color: theme.silhouette(theme.foreground)
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            id: sessionText
                            anchors.centerIn: parent
                            text: root.sessionLabel
                            font.pixelSize: 12
                            color: theme.muted
                            textFormat: Text.PlainText
                        }
                        MouseArea {
                            id: sessionHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: root.sessions.length > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.cycleSession()
                        }
                    }

                    // Energía
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 22

                        Repeater {
                            model: root.powerActions

                            delegate: Item {
                                width: 58
                                height: 58

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 12
                                    // Mismo estado `selected` que PowerButton.qml
                                    // del lock: al pasar el ratón el fondo sube a
                                    // 0.32 y el filo se enciende en acento (rojo
                                    // si es destructivo) y engorda.
                                    color: pwrHover.containsMouse
                                        ? Qt.alpha(modelData.destructive ? theme.danger : theme.accent, 0.32)
                                        : Qt.alpha(modelData.destructive ? theme.danger : theme.accent, 0.12)
                                    border.color: pwrHover.containsMouse
                                        ? Qt.alpha(modelData.destructive ? theme.danger : theme.accent, 0.9)
                                        : theme.silhouette(theme.foreground)
                                    border.width: pwrHover.containsMouse ? 1.5 : 1
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Behavior on border.color { ColorAnimation { duration: 140 } }
                                    Behavior on border.width { NumberAnimation { duration: 140 } }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.glyph
                                    font.family: theme.fontSymbols
                                    font.pixelSize: 22
                                    color: modelData.destructive ? theme.danger
                                        : (pwrHover.containsMouse ? theme.accent : theme.foreground)
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    textFormat: Text.PlainText
                                }
                                MouseArea {
                                    id: pwrHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.power(modelData.action)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── El velo de arranque ───────────────────────────────────────────────────
    // Un rectángulo NEGRO a pantalla completa que cubre todo hasta que arranca la
    // entrada. Tapa el primer fotograma (mientras el QML y la foto se colocan) y
    // es lo que da el "fundido desde negro": se desvanece a la vez que el panel
    // brota y se despliega, así que el arranque se ve como una animación continua
    // en vez de un salto. Sin Plymouth, esto ocurre ya DENTRO del greeter (X en
    // pie): no hay relevo de GPU que se pueda cortar.
    //
    // Va después del panel para quedar por encima, y no captura el ratón (un
    // `Rectangle` no escucha clics): los clics siguen llegando al fondo. Al
    // terminar el fundido se oculta del todo, para no dejar nada de por medio.
    Rectangle {
        id: introVeil
        anchors.fill: parent
        color: theme.background
        opacity: 1
        visible: opacity > 0.001
    }

    // El campo de contraseña es lo único que recibe teclado: se re-afirma solo.
    Timer {
        interval: 300
        repeat: true
        running: root.contentIn && !root.busy
        onTriggered: if (!pin.activeFocus) pin.forceActiveFocus()
    }

    // ── Animaciones ───────────────────────────────────────────────────────────
    // 0) El fundido de arranque: el velo negro se desvanece. Empieza a la vez
    //    que el nacimiento del panel (ver start()), para que el negro se levante
    //    justo mientras el panel brota. Duración en `Theme.introMs` (0 lo apaga).
    NumberAnimation {
        id: introAnim
        target: introVeil
        property: "opacity"
        from: 1
        to: 0
        duration: theme.introMs
        easing.type: Easing.OutCubic
    }

    // 1) Nacimiento: el cuadro brota del centro (encogido y translúcido) con un
    //    levísimo rebote. Sin candado: el filo de acento marca el origen.
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: lockContent; property: "scale"; from: 0; to: 1; duration: 340; easing.type: Easing.OutBack }
        NumberAnimation { target: lockContent; property: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutCubic }
    }

    Timer {
        id: growTimer
        interval: 280
        onTriggered: root.grow()
    }

    // 2) Despliegue: el cuadro se estira hasta el panel ancho. La anchura tira
    //    primero y la altura la sigue, con el radio relajándose.
    ParallelAnimation {
        id: growAnim
        NumberAnimation { target: lockContent; property: "implicitWidth"; to: root.panelW; duration: 500; easing.type: Easing.OutCubic }
        NumberAnimation { target: lockContent; property: "implicitHeight"; to: root.panelH; duration: 560; easing.type: Easing.OutCubic }
        NumberAnimation { target: lockBg; property: "radius"; to: root.panelRadius; duration: 500; easing.type: Easing.OutCubic }
    }
}
