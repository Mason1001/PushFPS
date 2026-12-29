// SPDX-License-Identifier: GPL-3.0-or-later
// Part of PushFPS. How each 16 x 16 block of the picture moved since the frame before, for the
// `stable` part of PushPictureClean.hlsl. Far things move little from frame to frame, and it is there
// that a console's upscale shimmers, so the search is short: up to 16 pixels, or near the motion the
// block and its neighbours had before. x, y: where the block was, in picture pixels; z: how well it
// matches (mean difference in luma); w: 1.
#include "PushPicture.hlsli"
Texture2D<float4> now : register(t0);      // half size
Texture2D<float4> before : register(t1);   // half size, the frame before
Texture2D<float4> older : register(t2);    // this pass's result for the frame before
RWTexture2D<float4> target : register(u0);

static const int kSamples = 25;
static float own[25];

float apart(int2 centre, int2 v, int2 last) {
    float sum = 0.0;
    [unroll] for (int k = 0; k < kSamples; ++k) {
        const int2 q = centre + int2(k % 5 - 2, k / 5 - 2) * 3 + int2((k / 5) & 1, k & 1);
        sum += abs(own[k] - before[clamp(q + v, int2(0, 0), last)].x);
    }
    return sum / kSamples;
}

[numthreads(8, 8, 1)]
void main(uint3 id : SV_DispatchThreadID) {
    const int2 p = int2(id.xy), low = int2(lowWidth, lowHeight);
    if (any(p >= low)) return;
    if (historyValid == 0) { target[p] = float4(0.0, 0.0, 1.0, 1.0); return; }
    const int2 last = int2((width + 1) / 2, (height + 1) / 2) - 1;
    const int2 centre = p * 8 + 4;
    [unroll] for (int k = 0; k < kSamples; ++k)
        own[k] = now[clamp(centre + int2(k % 5 - 2, k / 5 - 2) * 3 + int2((k / 5) & 1, k & 1), int2(0, 0), last)].x;
    int2 best = 0;
    // Standing still is believed first: another motion has to be clearly better.
    float least = apart(centre, best, last) - 0.4 / 255.0;
    const int2 around[5] = {int2(0, 0), int2(1, 0), int2(-1, 0), int2(0, 1), int2(0, -1)};
    [unroll] for (int a = 0; a < 5; ++a) {
        const float4 o = older[clamp(p + around[a], int2(0, 0), low - 1)];
        const int2 v = clamp(int2(round(o.xy * 0.5)), -48, 48);
        const float e = apart(centre, v, last) - 0.2 / 255.0;
        if (e < least) { least = e; best = v; }
    }
    [loop] for (int y = -8; y <= 8; y += 2) [loop] for (int x = -8; x <= 8; x += 2) {
        const float e = apart(centre, int2(x, y), last);
        if (e < least) { least = e; best = int2(x, y); }
    }
    [unroll] for (int r = 0; r < 2; ++r) {
        const int2 from = best;
        [loop] for (int n = 0; n < 9; ++n) {
            if (n == 4) continue;
            const int2 v = from + int2(n % 3 - 1, n / 3 - 1);
            const float e = apart(centre, v, last);
            if (e < least) { least = e; best = v; }
        }
    }
    const float m = apart(centre, best, last);
    // Between pixels: two steps of least squares on the slopes of the picture (Lucas and Kanade).
    float2 part = 0.0;
    [loop] for (int step = 0; step < 3; ++step) {
        float a = 1e-5, b = 0.0, c = 1e-5;
        float2 d = 0.0;
        [loop] for (int j = -9; j < 9; j += 2) [loop] for (int i = -9; i < 9; i += 2) {
            const int2 q = centre + int2(i, j);
            const float2 at = float2(q + best) + part;
            const int2 o = int2(floor(at)); const float2 f = at - float2(o);
            const float n00 = before[clamp(o, int2(0, 0), last)].x, n10 = before[clamp(o + int2(1, 0), int2(0, 0), last)].x;
            const float n01 = before[clamp(o + int2(0, 1), int2(0, 0), last)].x, n11 = before[clamp(o + int2(1, 1), int2(0, 0), last)].x;
            const float was = lerp(lerp(n00, n10, f.x), lerp(n01, n11, f.x), f.y);
            // Slopes of the picture now, over two pixels: the same whatever the step.
            const float gx = 0.5 * (now[clamp(q + int2(1, 0), int2(0, 0), last)].x - now[clamp(q - int2(1, 0), int2(0, 0), last)].x);
            const float gy = 0.5 * (now[clamp(q + int2(0, 1), int2(0, 0), last)].x - now[clamp(q - int2(0, 1), int2(0, 0), last)].x);
            const float e = now[clamp(q, int2(0, 0), last)].x - was;
            const float w = 1.0 / (1.0 + 400.0 * e * e);
            a += w * gx * gx; b += w * gx * gy; c += w * gy * gy;
            d += w * e * float2(gx, gy);
        }
        const float2 move = float2(c * d.x - b * d.y, a * d.y - b * d.x) / max(a * c - b * b, 1e-10);
        part = clamp(part + clamp(move, -0.6, 0.6), -1.0, 1.0);
    }
    const bool still = all(best == 0) && m < 1.0 / 255.0;
    target[p] = float4((float2(best) + (still ? 0.0 : part)) * 2.0, m, 1.0);
}
