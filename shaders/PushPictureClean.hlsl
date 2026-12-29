// SPDX-License-Identifier: GPL-3.0-or-later
// Part of PushFPS. The picture as display-coded luma and colour, before it is restored
// (PushPicture.hlsl): `clean` takes steps and noise out of places that are level, `stable`
// puts what the frame before had in the same place beside it, along the picture's motion, so far
// and fine things stop shimmering and gather detail.
#include "PushPicture.hlsli"
Texture2D<float4> source : register(t0);
Texture2D<float4> halfSize : register(t1);
Texture2D<float4> history : register(t2);
Texture2D<float4> motion : register(t3);   // PushPictureMotion.hlsl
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
        // Where this place was in the frame before: the motion of its own block or of the nearest one
        // beside it, whichever fits the 3 x 3 places around it better.
        const int2 low = int2(lowWidth, lowHeight) - 1, block = p / 16, h = p / 2;
        const int2 last = int2(width, height) - 1, halfLast = int2((width + 1) / 2, (height + 1) / 2) - 1;
        const int2 side = int2((p.x & 15) < 8 ? -1 : 1, (p.y & 15) < 8 ? -1 : 1);
        const int2 blocks[3] = {block, block + int2(side.x, 0), block + int2(0, side.y)};
        float2 v = 0.0;
        float wrong = 1e3;
        [unroll] for (int b = 0; b < 3; ++b) {
            const float2 candidate = motion[clamp(blocks[b], int2(0, 0), low)].xy;
            const int2 whole = int2(round(candidate));
            float sum = 0.0;
            [unroll] for (int k = 0; k < 9; ++k) {
                const int2 q = p + int2(k % 3 - 1, k / 3 - 1) * 2;
                sum += abs(halfSize[clamp(q / 2, int2(0, 0), halfLast)].x - history[clamp(q + whole, int2(0, 0), last)].x);
            }
            if (sum < wrong) { wrong = sum; v = candidate; }
        }
        wrong /= 9.0;
        // Read between pixels with a sharp kernel (Catmull-Rom), so nothing softens over the frames.
        const float2 at = float2(p) + v;
        const int2 base = int2(floor(at));
        const float2 f = at - float2(base);
        const float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
        const float2 w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f);
        const float wx[4] = {w0.x, w1.x, w2.x, w3.x}, wy[4] = {w0.y, w1.y, w2.y, w3.y};
        float3 old = 0.0;
        [branch] if (all(f == 0.0)) old = history[clamp(base, int2(0, 0), last)].xyz;
        else {
            [unroll] for (int n = 0; n < 16; ++n)
                old += history[clamp(base + int2(n % 4 - 1, n / 4 - 1), int2(0, 0), last)].xyz * wx[n % 4] * wy[n / 4];
        }
        // Never a value the place does not have around it now: no trails.
        float3 lo = c, hi = c, mean = 0.0;
        [unroll] for (int m = 0; m < 9; ++m) {
            const float3 s = toYcc(encode(source[clamp(p + int2(m % 3 - 1, m / 3 - 1), int2(0, 0), last)].rgb));
            lo = min(lo, s); hi = max(hi, s); mean += s;
        }
        mean /= 9.0;
        const float3 kept = clamp(old, lerp(mean, lo, 0.85), lerp(mean, hi, 0.85));
        const float inside = all(at >= 0.0) && all(at <= float2(last)) ? 1.0 : 0.0;
        // How far apart two frames of the same place may be: more where the place is full of detail.
        const float busy = hi.x - lo.x;
        const float good = 1.0 - smoothstep(0.006 + 0.10 * busy, 0.016 + 0.28 * busy, wrong);
        const float same = 1.0 - smoothstep(0.02 + 0.25 * busy, 0.05 + 0.6 * busy, abs(old.x - kept.x));
        // A fast place is blurred by its own movement and by the eye: less is taken from before.
        const float slow = 1.0 - 0.5 * smoothstep(16.0, 64.0, length(v));
        // Standing still the two frames are the same place exactly; moving, half as much is taken: the
        // motion is only known to about a fifth of a pixel.
        const float share = all(v == 0.0) ? 0.72 : 0.38;
        c = lerp(c, kept, share * stable * good * same * inside * slow);
    }
    target[p] = float4(c, level);
}
