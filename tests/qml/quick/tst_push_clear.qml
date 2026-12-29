// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
//
// The picture restoration's rows (PushClearRows.qml), the tuned settings, and the settings window.
import QtQuick
import QtQuick.Window
import QtTest
import Veyra
import "../qml/Veyra/PushClear.js" as Clear

Item {
    id: fixture
    width: 700; height: 1400
    PushQuickSetup { id: quick; width: 640; scope: "picture"; keepsProfiles: false }
    Window {
        id: owner
        width: 400; height: 300
        property int fullscreenAsked: 0
        property int sharpenKeys: 0
        function toggleFullscreen() { ++fullscreenAsked }
        function keyToggleSharpen() { ++sharpenKeys }
    }
    property var win: null

    TestCase {
        name: "PushClear"
        when: windowShown
        property var saved: ({})
        function init() { saved = veyra.preferences; veyra.preferences = ({}) }
        function cleanup() { if (fixture.win) { fixture.win.destroy(); fixture.win = null } veyra.preferences = saved }
        function control(parent, name) { const c = findChild(parent, name); verify(c !== null, name); return c }
        function now() { return Clear.read(veyra.preferences) }

        function test_switch_modes_and_looks() {
            const row = control(quick, "pushfps-clear-mode-row")
            verify(!row.visible)
            control(quick, "pushfps-clear").toggled(true)
            verify(now().on); compare(Clear.modeOf(now()), "auto")
            tryVerify(function() { return row.visible }, 3000)
            control(quick, "pushfps-clear-mode").picked("night")
            compare(Clear.modeOf(now()), "night")
            control(quick, "pushfps-clear-look").picked("miami")
            compare(now().look, "miami"); compare(now().style, 70)
            tryVerify(function() { return control(quick, "pushfps-clear-light") !== null }, 3000)
            control(quick, "pushfps-clear-light").moved(20)
            compare(now().light, 20); compare(Clear.modeOf(now()), "")
            // Colours and the warmth go both ways.
            tryVerify(function() { return findChild(quick, "pushfps-clear-reds") !== null }, 3000)
            compare(control(quick, "pushfps-clear-reds").from, -100)
            control(quick, "pushfps-clear-reds").moved(-30)
            control(quick, "pushfps-clear-temperature").moved(-20)
            compare(now().reds, -30); compare(now().temperature, -20)
            // Off keeps the values.
            control(quick, "pushfps-clear").toggled(false)
            verify(!now().on); compare(now().light, 20)
            control(quick, "pushfps-clear").toggled(true)
            verify(now().on); compare(now().light, 20)
        }
        function test_tuned_settings_come_back() {
            quick.setSharpen(100)
            veyra.nrAnyEnabled = true
            quick.applyTuned()
            compare(quick.sharpen, 35); compare(Clear.modeOf(now()), "auto"); verify(now().on)
            verify(!veyra.nrAnyEnabled); compare(veyra.preferences.pushVfgPerf, false)
        }
        function test_a_picture_as_large_as_the_screen_is_not_upscaled() {
            const high = veyra.sourceHeight
            veyra.srEnabled = false; veyra.sourceHeight = 2160; quick.screenHighOverride = 2160
            verify(!control(quick, "pushfps-upscale").enabled)
            quick.setUpscale(true); verify(!veyra.srEnabled)
            veyra.srEnabled = true
            verify(control(quick, "pushfps-upscale").enabled, "one left on can be switched off")
            quick.setUpscale(false); verify(!veyra.srEnabled)
            veyra.sourceHeight = high; quick.screenHighOverride = 0
        }
        function test_settings_window_holds_the_whole_panel() {
            const component = Qt.createComponent("../qml/Veyra/PushSettingsWindow.qml")
            verify(component.status === Component.Ready, component.errorString())
            fixture.win = component.createObject(fixture, { owner: owner })
            verify(fixture.win !== null, component.errorString())
            fixture.win.open()
            tryVerify(function() { return fixture.win.visible }, 3000)
            const panel = control(fixture.win.contentItem, "pushfps-settings-panel")
            const insp = control(panel, "pro-inspector")
            tryVerify(function() { return insp.visible && Math.abs(insp.width - (fixture.win.width - 16)) < 1 }, 3000, "the panel fills the window")
            verify(!insp.videoCover, "nothing is cut out of the picture for it")
            verify(!control(panel, "pro-overlay-split").visible)
            verify(control(panel, "pushfps-clear-row") !== null)
            fixture.win.toggle()
            tryVerify(function() { return !fixture.win.visible }, 3000)
        }
    }
}
