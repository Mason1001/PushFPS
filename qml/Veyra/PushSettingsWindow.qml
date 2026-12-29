// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
//
// The settings in a window of their own: Professional mode's whole panel (quick setup's cards and every
// tab), to stand on a second screen while the picture fills the first. An ordinary Windows window: it is
// moved, resized and closed like any other, has its own place in the taskbar, and never belongs on top of
// the picture's window. Everything in it is the panel Professional mode shows; nothing is kept here.
import QtQuick
import QtQuick.Window

Window {
    id: win
    objectName: "pushfps-settings-window"
    required property Window owner
    signal requestPage(string page)
    signal requestDialog(string key)
    signal toggled(bool shown)
    transientParent: null
    // Without the product name: VI Translator finds the picture by the window called PushFPS.
    title: qsTr("设置")
    color: Theme.bgOuter
    width: 560; height: 900
    minimumWidth: 420; minimumHeight: 480
    // What a page asks of the window it stands in (VPage.qml).
    readonly property string shownPage: "pro"
    readonly property string leavingPage: ""
    readonly property real leaveT: 0
    readonly property bool fullscreen: false
    readonly property bool maximized: visibility === Window.Maximized
    function toggleMaximized() { if (maximized) showNormal(); else showMaximized() }

    readonly property int screenCount: Qt.application.screens.length
    // A screen the picture is not on, else the picture's own.
    function otherScreen() {
        const all = Qt.application.screens, mine = owner.screen
        for (let i = 0; i < all.length; ++i)
            if (!mine || all[i].virtualX !== mine.virtualX || all[i].virtualY !== mine.virtualY) return all[i]
        return null
    }
    property bool placed: false
    function place() {
        // Where it was left, when that place is still on a screen.
        const saved = String(veyra.preferences.pushSettingsWindowRect || "").split(",").map(Number)
        const all = Qt.application.screens
        if (saved.length === 4 && saved.every(v => isFinite(v))) {
            for (let i = 0; i < all.length; ++i) {
                const s = all[i], cx = saved[0] + saved[2] / 2, top = saved[1] + 20
                if (cx > s.virtualX && cx < s.virtualX + s.width && top > s.virtualY && top < s.virtualY + s.height) {
                    x = saved[0]; y = saved[1]; width = saved[2]; height = saved[3]
                    return
                }
            }
        }
        const s = otherScreen() || owner.screen
        if (!s) return
        height = Math.min(900, Math.round(s.height * 0.85))
        x = Math.round(s.virtualX + (s.width - width) / 2)
        y = Math.round(s.virtualY + Math.max(40, (s.height - height) / 2))
    }
    function keepPlace() {
        if (visible && visibility === Window.Windowed)
            veyra.setPreference("pushSettingsWindowRect", [x, y, width, height].map(Math.round).join(","))
    }
    function open() {
        if (!placed) { place(); placed = true }
        panel.active = true
        show(); raise(); requestActivate()
        toggled(true)
    }
    function toggle() { if (visible) { keepPlace(); hide(); toggled(false) } else open() }
    onClosing: event => { event.accepted = false; keepPlace(); hide(); toggled(false) }
    Connections {
        target: win.owner
        function onClosing(event) { win.keepPlace(); win.hide() }
    }
    Shortcut { sequence: veyra.shortcuts.settingsWindow || ""; autoRepeat: false; onActivated: win.toggle() }
    Shortcut { sequence: veyra.shortcuts.sharpenToggle || ""; autoRepeat: false; onActivated: win.owner.keyToggleSharpen() }

    Item {
        id: stage
        anchors.fill: parent
        // Made when the window is first opened, and kept.
        Loader {
            id: panel
            active: false
            anchors.fill: parent
            sourceComponent: ProPage {
                objectName: "pushfps-settings-panel"
                pageId: "pro"
                home: stage
                overlay: true
                detached: true
                dragStripHeight: 0
                onRequestPage: p => win.requestPage(p)
                onRequestDialog: key => win.requestDialog(key)
                onRequestFullscreen: win.owner.toggleFullscreen()
            }
        }
    }
}
