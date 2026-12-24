#pragma once
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
//
// Fine sharpening of the picture (pref pushSharpen, 0..500 %). It runs in the colour
// grade's detail pass (shaders/ColorDetailApply.hlsl) on every real frame, before
// frame generation, at a one-pixel radius: the softness a console's own upscale
// leaves in a 4K picture. Adaptive: soft places get the most, edges that are
// already hard little, and up to 200 % the result stays within the range of its
// 3 x 3 neighbourhood, so no white or black halo; above that the room beyond the
// range grows with the amount (a user's request: stronger, outlines may show). A live value (no graph rebuild), kept
// here and not in ColorSettings so the preset schema stays unchanged.
#include <algorithm>
#include <atomic>
#include <cmath>

namespace veyra::pipeline {
inline constexpr float kPushSharpenMax = 5.0f;   // 500 %

inline std::atomic<float>& pushSharpenStore() {
    static std::atomic<float> value{0.0f};
    return value;
}
// 0 = off, 1 = 100 %, 5 = 500 %. Out-of-range and NaN values are clamped / reset.
inline void setPushSharpen(float value) {
    pushSharpenStore().store(std::isfinite(value) ? std::clamp(value, 0.0f, kPushSharpenMax) : 0.0f);
}
inline float pushSharpen() { return pushSharpenStore().load(); }
}
