// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
//
// "Keep the frame rate steady" (qml/Veyra/PushSteady.js): when the card counts as behind.
'use strict'
const t = require('./load.js')
const S = t.load('PushSteady.js')
const s = (real, made, more) => Object.assign({ running: true, settled: true, fgActive: true, fgMultiplierNow: 2, realFps: real, generatedFps: made }, more)

t.check(!S.behind(s(30, 30)) && !S.behind(s(30, 27)), 'all or nearly all generated frames shown')
t.check(S.behind(s(30, 0)) && S.behind(s(30, 12)), 'generated frames left out')
t.check(!S.behind(s(24, 24)) && !S.behind(s(22, 20)), 'the game slowing down is not the card')
t.check(S.behind(s(30, 60, { fgMultiplierNow: 4 })) && !S.behind(s(30, 90, { fgMultiplierNow: 4 })), 'the multiplier counts')
t.check(!S.behind(s(60, 0)), 'an output cap can hold generated frames of a 60 FPS game back')
t.check(!S.behind(s(4, 0)), 'a still picture')
for (const k of ['running', 'settled', 'fgActive']) t.check(!S.behind(s(30, 0, { [k]: false })), k + ' off: nothing to judge')
t.check(!S.behind(s(30, undefined)) && !S.behind(s(null, 0)) && !S.behind(null) && !S.behind({}), 'a missing figure is never "behind"')

let n = 0
for (let i = 0; i < 9; ++i) n = S.next(n, s(30, 5), true)
t.check(n === 9 && n < S.kSeconds, 'nine seconds are not enough')
t.same(S.next(n, s(30, 5), true), S.kSeconds, 'ten are')
t.same(S.next(n, s(30, 30), true), 0, 'one good second starts again')
t.same(S.next(n, s(30, 5), false), 0, 'nothing is counted while it is not watching')
t.done('push_steady')
