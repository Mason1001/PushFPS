#pragma once
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
//
// The picture restoration and colour pass (shaders/PushPicture*.hlsl): undoes the softness of a
// console's upscale with filters fitted for it, puts colour edges back where the luma has them,
// cleans flat places, and then shapes light and colour. Runs once a real frame at the size frame
// generation takes, on SDR pictures only. Live values (preference pushPicture, a JSON of whole
// percentages): nothing here rebuilds the graph, and with everything at 0 no pass is made.
#include <algorithm>
#include <array>
#include <cmath>
#include <mutex>

namespace veyra::pipeline::picture {
enum Value { Deblur, ChromaFix, FarHaze, Clean, Stable, Light, SmartColour, AutoWhite, Oled, Warmth, Ripple,
             Pinks, Reds, Oranges, Yellows, Greens, Blues, Temperature, StyleStrength, Count };
inline constexpr std::array<const char*, Count> kKeys{
    "deblur", "chroma", "far", "clean", "stable", "light", "colour", "white", "oled", "warmth", "ripple",
    "pinks", "reds", "oranges", "yellows", "greens", "blues", "temperature", "style"};
// From here to Temperature a value goes both ways, -1..1; every other one is 0..1.
inline constexpr bool bothWays(int i) { return i >= Pinks && i <= Temperature; }
enum class Style { None, Miami, Cinema, Real };

struct Settings {
    std::array<float, Count> value{};   // 0..1, or -1..1 (bothWays)
    Style style = Style::None;
    bool follow = false;   // suited to a dark scene by itself (PushPicture.hlsl `dim`)
    bool operator==(const Settings&) const = default;
    bool any() const {
        for (int i = 0; i < StyleStrength; ++i) if (value[size_t(i)] != 0.0f) return true;
        return style != Style::None && value[StyleStrength] > 0.0f;
    }
};
inline Settings clean(Settings s) {
    for (int i = 0; i < Count; ++i) {
        float& v = s.value[size_t(i)];
        v = std::isfinite(v) ? std::clamp(v, bothWays(i) ? -1.0f : 0.0f, 1.0f) : 0.0f;
    }
    return s;
}
// What a style is: contrast, colour, and the tint (Cb, Cr) of its shadows and of its lights.
struct Look { float contrast = 0, colour = 0, shadowCb = 0, shadowCr = 0, lightCb = 0, lightCr = 0; };
inline Look lookOf(const Settings& s) {
    Look look;
    switch (s.style) {
    case Style::Miami: look = {0.22f, 0.42f, 0.036f, 0.010f, 0.004f, 0.018f}; break;   // violet-blue shadows, rose lights
    case Style::Cinema: look = {0.32f, -0.10f, 0.022f, -0.020f, -0.024f, 0.014f}; break;   // teal shadows, warm lights
    case Style::Real: look = {0.10f, 0.05f, 0.0f, 0.0f, 0.0f, 0.0f}; break;
    default: return look;
    }
    const float k = s.value[StyleStrength];
    look.contrast *= k; look.colour *= k;
    look.shadowCb *= k; look.shadowCr *= k; look.lightCb *= k; look.lightCr *= k;
    return look;
}

struct Store { std::mutex mutex; Settings settings; };
inline Store& store() { static Store s; return s; }
inline void set(const Settings& s) { Store& t = store(); const std::lock_guard lock(t.mutex); t.settings = clean(s); }
inline Settings get() { Store& t = store(); const std::lock_guard lock(t.mutex); return t.settings; }
}
