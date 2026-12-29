// SPDX-License-Identifier: GPL-3.0-or-later
// Part of PushFPS. Restores what a console's upscale and a 4:2:0 capture take from a picture,
// then its light and colour (include/veyra/pipeline/PushPicture.h). Everything works on
// display-coded luma and colour of an SDR picture.
//   deblur        a 5 x 5 filter chosen per pixel by the direction and strength of its edge; the
//                 filters were fitted to undo an upscale, so they add detail without outlines
//   chromaFix     colour edges follow the luma's: within 3 x 3 colour samples, colour that goes
//                 with luma is moved to where the luma has its edge
//   farHaze       the veil over far things
//   light         opens dark regions and keeps bright ones, region by region (an edge-keeping base)
//   oled          deeper blacks, detail kept
//   ripple        takes the waves and steps of an upscale out of lines and far, broken detail
//   warmth        calms red, orange and yellow, never to grey; autoWhite takes the measured cast
//   temperature   the whole picture cooler or warmer; pinks .. blues one colour less or more
//   smartColour   more colour, but not for skin, sand, roads and what is strong already
//   style*        a look: contrast, colour and a tint for the shadows and the lights
#include "PushPicture.hlsli"
#include "PushPictureFilters.hlsli"
Texture2D<float4> picture : register(t0);
Texture2D<float4> halfSize : register(t1);
Texture2D<float4> base : register(t2);
Texture2D<float> cast : register(t3);
RWTexture2D<float4> target : register(u0);

float restored(int2 p, float centre) {
    const int2 last = int2(width, height) - 1;
    float v[25];
    [unroll] for (int k = 0; k < 25; ++k)
        v[k] = picture[clamp(p + int2(k % 5 - 2, k / 5 - 2), int2(0, 0), last)].x;
    float a = 0.0, b = 0.0, c = 0.0, lo = centre, hi = centre;
    [unroll] for (int j = 1; j < 4; ++j) {
        [unroll] for (int i = 1; i < 4; ++i) {
            const int n = j * 5 + i;
            const float gx = (v[n + 1] - v[n - 1]) * 0.5, gy = (v[n + 5] - v[n - 5]) * 0.5;
            a += gx * gx; b += gx * gy; c += gy * gy;
            lo = min(lo, v[n]); hi = max(hi, v[n]);
        }
    }
    const float d = sqrt((a - c) * (a - c) + 4.0 * b * b);
    const float s1 = sqrt(max((a + c + d) * 0.5, 0.0)), s2 = sqrt(max((a + c - d) * 0.5, 0.0));
    float angle = 0.5 * atan2(2.0 * b, a - c + 1e-12);
    if (angle < 0.0) angle += 3.14159265;
    const uint direction = uint(angle / 3.14159265 * 8.0 + 0.5) % 8;
    const float strength = s1 / 3.0;
    const uint index = ((strength > 0.03 ? 2 : strength > 0.008 ? 1 : 0) * 2
        + ((s1 - s2) / (s1 + s2 + 1e-6) > 0.5 ? 1 : 0)) * 8 + direction;
    float sum = 0.0;
    [unroll] for (int q = 0; q < 6; ++q) {
        const int4 n = int4(0, 1, 2, 3) + q * 4;
        const int4 m = n + int4(n.x > 11, n.y > 11, n.z > 11, n.w > 11);
        sum += dot(kRestore[index * 6 + q], float4(v[m.x], v[m.y], v[m.z], v[m.w]) - centre);
    }
    // Never far outside its neighbours: no outlines.
    const float room = (hi - lo) * 0.25;
    float to = lerp(centre, clamp(centre + sum, lo - room, hi + room), deblur);
    [branch] if (ripple > 0.0) {
        const float one = (s1 - s2) / (s1 + s2 + 1e-6);
        // Broken up in every direction: what an upscale makes of far leaves and signs. Less of the
        // sharpening there, or it draws the breaks.
        to = lerp(to, centre, 0.55 * ripple * (1.0 - smoothstep(0.10, 0.35, one)) * smoothstep(0.012, 0.05, strength));
        // Along a line (a wire, a pole, the edge of a sign) the picture hardly changes: its steps and
        // waves are averaged out along it, never across it.
        const float2 along = float2(-sin(angle), cos(angle));
        float run = 0.0, weight = 0.0;
        [unroll] for (int t = -2; t <= 2; ++t) {
            if (t == 0) continue;
            const float2 at = clamp(along * (t * 0.95) + 2.0, 0.0, 3.999);
            const int2 i = int2(at); const float2 f = at - float2(i);
            const int o = i.y * 5 + i.x;
            const float w = abs(t) == 1 ? 1.0 : 0.6;
            run += w * lerp(lerp(v[o], v[o + 1], f.x), lerp(v[o + 5], v[o + 6], f.x), f.y);
            weight += w;
        }
        const float change = run / weight - centre;
        const float limit = 0.30 * (hi - lo);
        to += 0.75 * ripple * smoothstep(0.45, 0.8, one) * smoothstep(0.006, 0.02, strength) * clamp(change, -limit, limit);
    }
    return to;
}

[numthreads(8, 8, 1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= width || id.y >= height) return;
    const int2 p = int2(id.xy);
    // A dark scene (night, indoors) by itself: more light in the shadows, and nothing that reads the
    // colour of lamps as a tint or the dark as haze.
    const float dim = follow > 0.5 ? 1.0 - smoothstep(0.10, 0.22, cast[int2(3, 0)]) : 0.0;
    const float haze = farHaze * (1.0 - dim), white = autoWhite * (1.0 - dim);
    const float lift = light * (1.0 + 0.6 * dim);
    const float4 input = picture[p];
    float3 c = input.xyz;
    [branch] if (deblur + ripple > 0.0) c.x += (restored(p, input.x) - input.x) * (1.0 - input.w);
    [branch] if (chromaFix > 0.0) {
        const int2 h = p / 2, last = int2((width + 1) / 2, (height + 1) / 2) - 1;
        float3 mean = 0.0, own[9];
        [unroll] for (int k = 0; k < 9; ++k) {
            own[k] = halfSize[clamp(h + int2(k % 3 - 1, k / 3 - 1), int2(0, 0), last)].xyz;
            mean += own[k];
        }
        mean /= 9.0;
        float3 variance = 0.0; float2 together = 0.0;
        [unroll] for (int n = 0; n < 9; ++n) {
            const float3 e = own[n] - mean;
            variance += e * e; together += e.x * e.yz;
        }
        variance /= 9.0; together /= 9.0;
        // What this pixel's luma is at the colour's own resolution.
        const int2 side = int2((p.x & 1) != 0 ? 1 : -1, (p.y & 1) != 0 ? 1 : -1);
        const float coarse = 0.5625 * own[4].x + 0.1875 * (own[4 + side.x].x + own[4 + 3 * side.y].x)
            + 0.0625 * own[4 + side.x + 3 * side.y].x;
        const float2 agree = saturate(together * together / (variance.x * variance.yz + 1e-9));
        const float2 move = together / (variance.x + 4e-4) * (c.x - coarse) * agree;
        const float2 reach = 1.5 * sqrt(variance.yz) + 0.004;
        c.yz += chromaFix * clamp(move, -reach, reach);
    }

    // Bilinear between the four blocks around this pixel (16 pixels a block).
    const float2 g = (float2(p) + 0.5) / 16.0 - 0.5, f = frac(g);
    const int2 i0 = int2(floor(g)), top = int2(lowWidth, lowHeight) - 1;
    const float4 b = lerp(
        lerp(base[clamp(i0, int2(0, 0), top)], base[clamp(i0 + int2(1, 0), int2(0, 0), top)], f.x),
        lerp(base[clamp(i0 + int2(0, 1), int2(0, 0), top)], base[clamp(i0 + int2(1, 1), int2(0, 0), top)], f.x), f.y);

    [branch] if (haze > 0.0) {
        // Far: where the darkest channel of a whole region is raised, above the lower part of the
        // picture (the ground at the player's feet). A bright even sky is left alone.
        const float place = 1.0 - smoothstep(0.55, 0.85, (p.y + 0.5) / height);
        const float sky = smoothstep(0.55, 0.75, b.z);
        const float3 rgb = toRgb(c);
        const float own = max(min(rgb.r, min(rgb.g, rgb.b)), 0.0);
        const float veil = haze * place * (1.0 - sky) * min(0.55 * smoothstep(0.08, 0.40, b.z) * b.z, 0.5 * own);
        // What was behind the veil keeps the brightness of the place: clearer, not darker.
        const float3 cleared = toYcc((rgb - veil) / (1.0 - veil));
        c = cleared * clamp(lerp(1.0, c.x / max(cleared.x, 0.02), 0.65), 1.0, 1.6);
    }

    const float before = max(c.x, 1e-4);
    float y = saturate(before);
    [branch] if (lift > 0.0) {
        const float region = saturate(b.x * y + b.y);
        const float dark = 1.0 - region;
        const float lifted = region + lift * region * dark * dark * (0.45 + 0.75 * dark * dark);
        y = lifted + (y - region) * lerp(1.0, lifted / max(region, 0.02), 0.6) * (1.0 + 0.30 * lift);
    }
    if (styleContrast != 0.0) {
        const float s = y * y * (3.0 - 2.0 * y);
        y = lerp(y, s, styleContrast);
    }
    if (oled > 0.0) y -= oled * 0.45 * y * exp(-y / 0.055);
    y = max(y, 0.0);
    // Colour goes with brightness, so a lifted place does not turn grey.
    c = float3(y, c.yz * clamp(y / before, 0.0, 1.8));

    float2 tint = c.yz / max(y, 0.04);
    const float amount = length(tint);
    const float2 way = tint / max(amount, 1e-4);
    // 1 for skin, sand and wood (the hues between red and yellow).
    const float skin = smoothstep(0.72, 0.90, dot(way, float2(-0.848, 0.530)));
    if (white > 0.0) {
        const float2 found = float2(cast[int2(0, 0)], cast[int2(1, 0)]);
        // A strong cast is the scene's own light (a sunset, a neon street): only half is taken.
        const float2 take = found * lerp(0.8, 0.3, smoothstep(0.04, 0.11, length(found)));
        c.yz -= white * take * y * (1.0 - 0.6 * skin * smoothstep(0.10, 0.25, amount)) * (1.0 - smoothstep(0.25, 0.5, amount));
    }
    if (temperature != 0.0) {
        // White lettering and the brightest lights stay white.
        const float where = 1.0 - smoothstep(0.86, 0.98, y);
        c.yz += temperature * float2(-0.075, 0.050) * y * where;
    }
    // The six colours around the wheel, each going over into the next.
    const float hue = atan2(c.z, c.y + 1e-6) * 57.29578;
    const float turn = hue < 67.2 ? hue + 360.0 : hue;
    const float at[7] = {67.2, 102.9, 138.4, 174.8, 229.7, 354.8, 427.2};
    const float own[7] = {pinks, reds, oranges, yellows, greens, blues, pinks};
    float chosen = 0.0;
    [unroll] for (int h = 0; h < 6; ++h)
        if (turn >= at[h] && turn <= at[h + 1]) chosen = lerp(own[h], own[h + 1], smoothstep(0.0, 1.0, (turn - at[h]) / (at[h + 1] - at[h])));
    if (warmth > 0.0) {
        // Red through yellow: at most half of the colour goes, so nothing turns grey. Skin keeps more.
        const float hot = smoothstep(78.0, 100.0, turn) * (1.0 - smoothstep(180.0, 208.0, turn));
        c.yz *= 1.0 - 0.5 * warmth * hot * (1.0 - 0.45 * skin * smoothstep(0.10, 0.2, amount) * (1.0 - smoothstep(0.35, 0.5, amount)));
    }
    c.yz *= 1.0 + chosen * (chosen < 0.0 ? 0.9 : 0.7);
    const float colour = smartColour * 0.65 * (1.0 - 0.95 * skin) * smoothstep(0.06, 0.20, amount)
        * (1.0 - smoothstep(0.45, 0.9, amount));
    c.yz *= 1.0 + colour + styleColour * smoothstep(0.02, 0.10, amount);
    c.yz += float2(shadowCb, shadowCr) * (1.0 - smoothstep(0.0, 0.5, y)) * smoothstep(0.0, 0.10, y)
          + float2(lightCb, lightCr) * smoothstep(0.35, 0.9, y) * (1.0 - smoothstep(0.92, 1.0, y));

    float3 rgb = max(toRgb(c), 0.0);
    // A channel past white would lose its colour there: the whole pixel is brought back instead.
    const float most = max(rgb.r, max(rgb.g, rgb.b));
    if (most > 1.0) rgb /= most;
    // Half a step of fixed noise where steps were taken out, so eight bits do not bring them back.
    const float noise = frac(52.9829189 * frac(dot(float2(p), float2(0.06711056, 0.00583715)))) - 0.5;
    rgb += noise * input.w / 255.0;
    target[p] = float4(decode(rgb), 1.0);
}
