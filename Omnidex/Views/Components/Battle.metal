#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float battleHash(float n) {
    return fract(sin(n * 91.3458) * 47453.5453);
}

// 衝擊波：一圈往外擴的漣漪，把底下的畫面往外推
[[ stitchable ]] float2 shockwave(float2 position, float2 center, float radius, float width, float amplitude) {
    float2 delta = position - center;
    float dist = length(delta);
    float diff = dist - radius;
    if (dist < 0.001 || abs(diff) > width) { return position; }
    float wave = cos(diff / width * M_PI_2_F);
    return position - delta / dist * wave * wave * amplitude;
}

// 故障雜訊：RGB 分離加上隨機錯位的橫條
[[ stitchable ]] half4 chromaticGlitch(float2 position, SwiftUI::Layer layer, float amount, float time) {
    float band = floor(position.y / 7.0);
    float n = battleHash(band + floor(time * 24.0) * 17.0);
    float jump = n > 0.72 ? (n - 0.86) * 9.0 : 0.0;
    float shift = amount * 0.5;
    float2 base = position + float2(jump * amount, 0.0);
    half4 r = layer.sample(base + float2(shift, 0.0));
    half4 g = layer.sample(base);
    half4 b = layer.sample(base - float2(shift, 0.0));
    return half4(r.r, g.g, b.b, max(g.a, max(r.a, b.a)));
}

// 命中閃白，再淡成元素色／紅色的殘光（顏色是預乘 alpha）
[[ stitchable ]] half4 hitFlash(float2 position, half4 color, float white, half4 tint, float tintAmount) {
    if (color.a == 0.0h) { return color; }
    half3 rgb = mix(color.rgb, tint.rgb * color.a, half(tintAmount));
    rgb = mix(rgb, half3(color.a), half(white));
    return half4(rgb, color.a);
}

// 必殺演出的速度線：一條條往後掃的亮線
[[ stitchable ]] half4 speedLines(float2 position, half4 color, float2 size, float time, half4 tint, float direction) {
    float rows = 46.0;
    float y = position.y / size.y * rows;
    float row = floor(y);
    float seed = battleHash(row + 3.0);
    float speed = 1.6 + seed * 2.6;
    float x = fract(position.x / size.x * 0.55 * direction + time * speed + seed * 7.0);
    float streak = smoothstep(0.0, 0.5, x) * smoothstep(1.0, 0.92, x);
    float thickness = 1.0 - smoothstep(0.12, 0.5, abs(fract(y) - 0.5));
    float visible = step(0.45, battleHash(row * 1.7 + 11.0));
    float light = streak * thickness * visible;
    half3 rgb = mix(tint.rgb, half3(1.0h), half(seed * 0.7)) * half(light);
    return half4(rgb, half(light));
}
