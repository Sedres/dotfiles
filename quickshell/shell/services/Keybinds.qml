pragma Singleton

import QtQuick
import Quickshell

import qs.services

Singleton {
    id: root
    property bool menuActive: false
    readonly property bool isOpen: menuActive

    function open(): void {
        Surfaces.open("keybinds")
        root.menuActive = true
    }

    function close(): void {
        root.menuActive = false
    }

    function toggle(): void {
        if (root.menuActive) root.close()
        else root.open()
    }
}