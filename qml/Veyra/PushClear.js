// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
.pragma library

// The picture restoration and colour pass (pipeline/PushPicture.h): its preference pushPicture, a JSON of
// whole percentages, and the ready modes. Pure rules, no Qt: tests/js/push_clear_test.js.
var keys = ["deblur", "chroma", "far", "clean", "stable", "light", "colour", "white", "oled", "warmth", "ripple",
            "pinks", "reds", "oranges", "yellows", "greens", "blues", "temperature", "style"]
// These go both ways, -100..100 (pipeline/PushPicture.h bothWays).
var signedKeys = ["pinks", "reds", "oranges", "yellows", "greens", "blues", "temperature"]
var styles = ["none", "miami", "cinema", "real"]
var modeIds = ["auto", "day", "night", "natural"]

// Restoration alone changes no colour; the modes differ in light and colour.
var modes = {
    "auto":    { deblur: 100, chroma: 100, clean: 100, stable: 80, ripple: 70, far: 35, light: 50, colour: 55, white: 40, oled: 35, warmth: 40, temperature: -15, pinks: 0, reds: 0, oranges: 0, yellows: 0, greens: 0, blues: 0, follow: true },
    "day":     { deblur: 100, chroma: 100, clean: 100, stable: 80, ripple: 70, far: 45, light: 40, colour: 55, white: 50, oled: 30, warmth: 45, temperature: -15, pinks: 0, reds: 0, oranges: 0, yellows: 0, greens: 0, blues: 0, follow: false },
    "night":   { deblur: 100, chroma: 100, clean: 100, stable: 80, ripple: 70, far: 0, light: 80, colour: 55, white: 0, oled: 45, warmth: 0, temperature: 0, pinks: 0, reds: 0, oranges: 0, yellows: 0, greens: 0, blues: 0, follow: false },
    "natural": { deblur: 100, chroma: 100, clean: 100, stable: 80, ripple: 70, far: 0, light: 0, colour: 0, white: 0, oled: 0, warmth: 0, temperature: 0, pinks: 0, reds: 0, oranges: 0, yellows: 0, greens: 0, blues: 0, follow: false }
}

function percent(v, key) {
    var n = typeof v === "number" ? v : NaN
    return isFinite(n) ? Math.round(Math.max(signedKeys.indexOf(key) >= 0 ? -100 : 0, Math.min(100, n))) : 0
}
// Anything damaged reads as switched off.
function read(prefs) {
    var raw = null
    try { raw = JSON.parse(String((prefs || {}).pushPicture || "{}")) } catch (e) { raw = null }
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) raw = {}
    var out = { on: raw.on === true, follow: raw.follow === true, look: styles.indexOf(raw.look) >= 0 ? raw.look : "none" }
    for (var i = 0; i < keys.length; ++i) out[keys[i]] = percent(raw[keys[i]], keys[i])
    return out
}
function text(s) {
    var out = { on: s.on === true, follow: s.follow === true, look: styles.indexOf(s.look) >= 0 ? s.look : "none" }
    for (var i = 0; i < keys.length; ++i) out[keys[i]] = percent(s[keys[i]], keys[i])
    return JSON.stringify(out)
}
function copy(s) { return JSON.parse(text(s)) }
function withValue(s, key, v) { var out = copy(s); out[key] = percent(v, key); return out }
// A mode sets everything but the style, which is a choice of its own.
function withMode(s, id) {
    var out = copy(s), m = modes[id]
    if (!m) return out
    for (var k in m) out[k] = m[k]
    out.on = true
    return out
}
function withLook(s, id) {
    var out = copy(s)
    out.look = styles.indexOf(id) >= 0 ? id : "none"
    if (out.look !== "none" && out.style === 0) out.style = 70
    if (out.look !== "none") out.on = true
    return out
}
// The mode the values are, or "" when something was changed by hand.
function modeOf(s) {
    for (var i = 0; i < modeIds.length; ++i) {
        var m = modes[modeIds[i]], same = true
        for (var k in m) if (s[k] !== m[k]) { same = false; break }
        if (same) return modeIds[i]
    }
    return ""
}
