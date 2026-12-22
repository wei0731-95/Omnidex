#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// 全息箔光：隨傾斜角度移動的彩虹帶 + 斜向反光 + 閃爍亮點。
// 套在黑色圖層上，再用 plusLighter 疊加到卡片。
[[ stitchable ]] half4 holoFoil(float2 position, half4 color, float2 size, float2 tilt, float time, float strength) {
    if (color.a == 0.0h) { return color; }
    float2 uv = position / size;

    float band = (uv.x * 0.8 + uv.y * 1.3) * 2.6 + tilt.x * 2.2 + tilt.y * 1.4 + time * 0.08;
    float3 rainbow = 0.5 + 0.5 * cos(6.28318 * (band + float3(0.0, 0.33, 0.67)));

    float diagonal = fract(uv.x * 0.9 - uv.y * 0.55 + tilt.x * 0.5 - tilt.y * 0.3 + time * 0.04);
    float stripe = 1.0 - smoothstep(0.0, 0.09, abs(diagonal - 0.5));

    // 圓形柔光 + 十字星芒的閃點（不是方塊像素）
    float2 grid = position / 11.0;
    float2 cell = floor(grid);
    float2 local = fract(grid) - 0.5;
    float n = fract(sin(dot(cell, float2(12.9898, 78.233))) * 43758.5453);
    float twinkle = 0.0;
    if (n > 0.972) {
        float2 offset = float2(fract(n * 13.7) - 0.5, fract(n * 7.3) - 0.5) * 0.4;
        float2 d = local - offset;
        float core = smoothstep(0.16, 0.0, length(d));
        float glint = smoothstep(0.045, 0.0, abs(d.x)) * smoothstep(0.42, 0.0, abs(d.y))
                    + smoothstep(0.045, 0.0, abs(d.y)) * smoothstep(0.42, 0.0, abs(d.x));
        float pulse = max(0.0, sin(time * 2.6 + n * 60.0 + (tilt.x - tilt.y) * 5.0));
        twinkle = (core + glint * 0.55) * pulse * pulse;
    }

    float3 light = rainbow * 0.28 * strength + stripe * 0.45 * strength + twinkle * 0.9 * strength;
    return half4(half3(light), 1.0h);
}

// 星空：亂數星點，依時間閃爍
[[ stitchable ]] half4 starfield(float2 position, half4 color, float2 size, float time, float density) {
    float3 total = float3(0.0);
    for (int layer = 0; layer < 3; layer++) {
        float scale = 26.0 + float(layer) * 18.0;
        float2 grid = position / scale;
        float2 cell = floor(grid);
        float2 local = fract(grid) - 0.5;
        float n = fract(sin(dot(cell + float(layer) * 17.0, float2(127.1, 311.7))) * 43758.5453);
        if (n > 1.0 - density * (0.6 + 0.4 * float(layer))) {
            float2 offset = float2(fract(n * 13.7) - 0.5, fract(n * 7.3) - 0.5) * 0.6;
            float d = length(local - offset);
            float twinkle = 0.55 + 0.45 * sin(time * (1.0 + n * 3.0) + n * 40.0);
            float radius = 0.045 + 0.03 * fract(n * 3.1);
            float glow = smoothstep(radius * 3.5, 0.0, d) * 0.25;
            float brightness = (smoothstep(radius, 0.0, d) + glow) * twinkle * (1.0 - float(layer) * 0.25);
            float3 tint = mix(float3(1.0, 0.92, 0.75), float3(0.75, 0.85, 1.0), fract(n * 91.0));
            total += tint * brightness;
        }
    }
    return half4(half3(total), 1.0h);
}
