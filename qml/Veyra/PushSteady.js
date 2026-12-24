// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
.pragma library

// "Keep the frame rate steady" (preference pushKeepSmooth, off unless switched on). Pure rules, no Qt:
// tests/js/push_steady_test.js runs them in Node.
//
// AI picture enhancement and frame generation share one frame time. On a card where both do not fit,
// generated frames come late and are left out, and the picture falls back towards the game's own rate:
// on an RTX 3060 Ti with a 1440p capture, enhancement on made 40 ms of work in a 33 ms frame. While this
// is on, Main.qml reads the live figures once a second and switches the enhancement off when that lasts.

// How long the card has to be behind, second after second, before anything is done: a change of settings
// or a new scene takes a few seconds to settle.
var kSeconds = 10
// Generated frames shown, as a share of what the multiplier asks for.
var kShare = 0.7

function num(v) {
    if (typeof v !== "number" && typeof v !== "string") return NaN
    return v === "" ? NaN : Number(v)
}

// One second: is the card behind? The generated frames are judged against the game's own frames of the
// same second, so a game that slows down by itself is never taken for a slow card.
function behind(stats) {
    if (!stats || stats.running !== true || stats.settled !== true || stats.fgActive !== true) return false
    var mult = num(stats.fgMultiplierNow), real = num(stats.realFps), made = num(stats.generatedFps)
    // Above about 45 game frames a second an output cap can be what holds generated frames back.
    if (!(mult >= 2) || !(real >= 10 && real <= 45) || !(made >= 0)) return false
    return made < kShare * real * (mult - 1)
}

// The seconds in a row the card has been behind, after this one.
function next(count, stats, watching) {
    return watching && behind(stats) ? count + 1 : 0
}
