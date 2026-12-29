// SPDX-License-Identifier: GPL-3.0-or-later
// Part of PushFPS. The picture as display-coded luma and colour, before it is restored
// (PushPicture.hlsl): `clean` takes steps and noise out of places that are level, `stable`
// takes the flicker of a place that stands still out of it.
#include "PushPicture.hlsli"
Texture2D<float4> source : register(t0);
Texture2D<float4> halfSize : register(t1);
Texture2D<float4> history : register(t2);
RWTexture2D<float4> target : register(u0);

[numthreads(8, 8, 1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= width || id.y >= height) return;
    const int2 p = int2(id.xy);
    float3 c = toYcc(encode(source[p].rgb));
    float level = 0.0;
    [branch] if (clean > 0.0) {
        const int2 h = p / 2, last = int2((width + 1) / 2, (height + 1) / 2) - 1;
        const int2 taps[12] = {int2(-7, 0), int2(7, 0), int2(0, -7), int2(0, 7), int2(-4, -4), int2(4, 4),
                               int2(-4, 4), int2(4, -4), int2(-2, 1), int2(2, -1), int2(1, 2), int2(-1, -2)};
        const float3 centre = halfSize[h].xyz;
        float3 mean = centre;
        float spread = 0.0;
        [unroll] for (int k = 0; k < 12; ++k) {
            const float3 v = halfSize[clamp(h + taps[k], int2(0, 0), last)].xyz;
            mean += v;
            spread = max(spread, max(abs(v.x - centre.x), 0.7 * max(abs(v.y - centre.y), abs(v.z - centre.z))));
        }
        mean /= 13.0;
        // Flat: twelve places up to 14 pixels away are all within about one step of this one.
        level = clean * (1.0 - smoothstep(1.1 / 255.0, 2.2 / 255.0, spread))
            * (1.0 - smoothstep(2.0 / 255.0, 4.0 / 255.0, abs(c.x - mean.x)));
        c = lerp(c, mean, level);
    }
    [branch] if (stable > 0.0 && historyValid != 0) {
        const float3 before = history[p].xyz;
        // Judged on 3 x 3 places together, so noise alone does not read as movement.
        const int2 h = p / 2, last = int2((width + 1) / 2, (height + 1) / 2) - 1;
        float moved = 0.0;
        [unroll] for (int k = 0; k < 9; ++k) {
            const int2 q = clamp(p + int2(k % 3 - 1, k / 3 - 1) * 2, int2(0, 0), int2(width, height) - 1);
            moved += abs(halfSize[min(q / 2, last)].x - history[q].x);
        }
        const float still = 1.0 - smoothstep(1.5 / 255.0, 4.0 / 255.0, moved / 9.0);
        const float close = 1.0 - smoothstep(3.0 / 255.0, 8.0 / 255.0, abs(before.x - c.x));
        c = lerp(c, before, 0.65 * stable * still * close);
    }
    target[p] = float4(c, level);
}
