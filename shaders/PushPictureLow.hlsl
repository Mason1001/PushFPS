// SPDX-License-Identifier: GPL-3.0-or-later
// Part of PushFPS. The small pictures the restoration pass (PushPicture.hlsl) reads:
//   stage 0   half size, display-coded luma and colour (w = darkest channel)
//   stage 1   blocks of 8 x 8 half pixels: mean luma, mean square, mean of the darkest channel
//   stage 2/3 blur of the blocks, across and down
//   stage 4   the edge-keeping base of the luma (a guided filter): base = x * luma + y
//   stage 5/6 the same blur of stage 4's result
//   stage 7   the picture's colour cast, followed slowly from frame to frame
#include "PushPicture.hlsli"
Texture2D<float4> source : register(t0);
RWTexture2D<float4> target : register(u0);
RWTexture2D<float> state : register(u1);

[numthreads(8, 8, 1)]
void main(uint3 id : SV_DispatchThreadID) {
    const int2 p = int2(id.xy);
    if (stage == 0) {
        const int2 size = int2((width + 1) / 2, (height + 1) / 2);
        if (any(p >= size)) return;
        const int2 last = int2(width, height) - 1;
        float4 sum = 0.0;
        [unroll] for (int k = 0; k < 4; ++k) {
            const float3 c = encode(source[min(p * 2 + int2(k & 1, k >> 1), last)].rgb);
            sum += float4(toYcc(c), min(c.r, min(c.g, c.b)));
        }
        target[p] = sum * 0.25;
        return;
    }
    if (stage == 7) {
        if (any(p != 0)) return;
        // Places of middle brightness with little colour are what a neutral surface looks like;
        // their common tint is the cast. Strong colours (neon, sky, cars) say nothing about it.
        const int2 size = int2((width + 1) / 2, (height + 1) / 2);
        float3 sum = 0.0;
        float bright = 0.0;
        [loop] for (int y = 0; y < 36; ++y) {
            [loop] for (int x = 0; x < 64; ++x) {
                const float3 c = source[int2((x + 0.5) * size.x / 64.0, (y + 0.5) * size.y / 36.0)].xyz;
                bright += c.x;
                const float2 tint = c.yz / max(c.x, 0.05);
                const float w = smoothstep(0.10, 0.25, c.x) * (1.0 - smoothstep(0.80, 0.95, c.x))
                    * (1.0 - smoothstep(0.08, 0.24, length(tint)));
                sum += float3(tint, 1.0) * w;
            }
        }
        // Too few such places (a dark night, a menu): keep what was found before.
        const bool enough = sum.z > 90.0;
        const float2 now = enough ? clamp(sum.xy / max(sum.z, 1.0), -0.12, 0.12) : float2(state[int2(0, 0)], state[int2(1, 0)]);
        const float pace = state[int2(2, 0)] > 0.5 ? 0.02 : 1.0;
        state[int2(0, 0)] = lerp(state[int2(0, 0)], now.x, pace);
        state[int2(1, 0)] = lerp(state[int2(1, 0)], now.y, pace);
        if (enough) state[int2(2, 0)] = 1.0;
        // How bright the scene is, followed over about a second.
        const float level = bright / (64.0 * 36.0);
        state[int2(3, 0)] = state[int2(4, 0)] > 0.5 ? lerp(state[int2(3, 0)], level, 0.04) : level;
        state[int2(4, 0)] = 1.0;
        return;
    }
    const int2 low = int2(lowWidth, lowHeight);
    if (any(p >= low)) return;
    if (stage == 1) {
        const int2 last = int2((width + 1) / 2, (height + 1) / 2) - 1;
        float4 sum = 0.0;
        [loop] for (int y = 0; y < 8; y += 2) {
            [loop] for (int x = 0; x < 8; x += 2) {
                const float4 c = source[min(p * 8 + int2(x, y), last)];
                sum += float4(c.x, c.x * c.x, c.w, 1.0);
            }
        }
        target[p] = sum / sum.w;
    } else if (stage == 4) {
        const float4 m = source[p];
        const float variance = max(m.y - m.x * m.x, 0.0);
        const float a = variance / (variance + 0.012);
        target[p] = float4(a, m.x * (1.0 - a), m.z, 1.0);
    } else {
        const int2 dir = (stage == 2 || stage == 5) ? int2(1, 0) : int2(0, 1);
        float4 sum = 0.0;
        float total = 0.0;
        [unroll] for (int k = -4; k <= 4; ++k) {
            const float w = exp(-k * k / 9.0);
            sum += source[clamp(p + dir * k, int2(0, 0), low - 1)] * w;
            total += w;
        }
        target[p] = sum / total;
    }
}
