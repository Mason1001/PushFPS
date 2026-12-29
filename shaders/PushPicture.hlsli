// SPDX-License-Identifier: GPL-3.0-or-later
// Part of PushFPS, a modified version of Veyra. The picture restoration and colour pass
// (include/veyra/pipeline/PushPicture.h): shared constants and colour conversions.
cbuffer Params : register(b0) {
    uint width; uint height; uint lowWidth; uint lowHeight;
    uint stage; uint historyValid; float deblur; float chromaFix;
    float farHaze; float clean; float stable; float light;
    float smartColour; float autoWhite; float oled; float warmth;
    float styleContrast; float styleColour; float shadowCb; float shadowCr;
    float lightCb; float lightCr; float follow; float ripple;   // follow: 1 = suited to a dark scene by itself
    float pinks; float reds; float oranges; float yellows;   // -1..1: less or more of that colour
    float greens; float blues; float temperature; float pad0; // temperature -1 (cooler) .. 1 (warmer)
};

float3 encode(float3 c) {
    c = saturate(c);
    return lerp(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, step(c, 0.0031308));
}
float3 decode(float3 c) {
    c = saturate(c);
    return lerp(pow((c + 0.055) / 1.055, 2.4), c / 12.92, step(c, 0.04045));
}
// Luma and the two colour differences of display-coded BT.709.
float3 toYcc(float3 c) {
    const float y = dot(c, float3(0.2126, 0.7152, 0.0722));
    return float3(y, (c.b - y) / 1.8556, (c.r - y) / 1.5748);
}
float3 toRgb(float3 c) {
    return float3(c.x + 1.5748 * c.z, c.x - 0.1873 * c.y - 0.4681 * c.z, c.x + 1.8556 * c.y);
}
