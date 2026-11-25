#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static inline float echoHash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static inline float echoSmoothNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = echoHash21(i);
    float b = echoHash21(i + float2(1.0, 0.0));
    float c = echoHash21(i + float2(0.0, 1.0));
    float d = echoHash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

/// 着色器 1：EchoRipple — 沉封入水时的光学水波折射（带全局时间平滑归零包络，消除卸载跳变）
[[ stitchable ]] float2 echoRipple(
    float2 position,
    float2 origin,
    float elapsed,
    float amplitude,
    float frequency,
    float decay,
    float speed
) {
    if (elapsed <= 0.0001 || elapsed >= 0.74 || amplitude <= 0.0001) {
        return position;
    }
    float2 delta = position - origin;
    float dist = length(delta);
    float waveFront = elapsed * speed;
    float delay = dist / max(speed, 1.0);
    float localTime = max(0.0, elapsed - delay);

    float band = exp(-abs(dist - waveFront) * 0.022);
    // 严格遵守 MSL smoothstep(edge0 < edge1) 规范
    float globalFade = 1.0 - smoothstep(0.44, 0.74, elapsed);
    float ripple = sin(frequency * localTime) * exp(-decay * localTime) * band * globalFade;
    float2 dir = dist > 0.001 ? (delta / dist) : float2(0.0);
    return position + dir * (ripple * amplitude);
}

/// 着色器 2：FrostDissolve — 拂霜开封有机冰霜溶解（严格遵守 Premultiplied Alpha，零圆角杂边）
[[ stitchable ]] half4 frostDissolve(
    float2 position,
    SwiftUI::Layer layer,
    float2 size,
    float2 touchPoint,
    float progress,
    float isDark
) {
    half4 original = layer.sample(position);
    // P0-10 修复：圆角外侧全透明像素直接归零，杜绝 rgb > 0, a == 0 造成的加法亮斑方框
    if (original.a <= 0.001h) {
        return half4(0.0h);
    }

    half3 unpremul = clamp(original.rgb / original.a, 0.0h, 1.0h);
    float2 uv = position / max(size, float2(1.0));

    float n1 = echoSmoothNoise(uv * 11.0);
    float n2 = echoSmoothNoise(uv * 27.0) * 0.45;
    float organic = (n1 + n2) / 1.45;

    float2 touchUV = touchPoint / max(size, float2(1.0));
    float dist = length((uv - touchUV) * float2(1.0, size.y / max(size.x, 1.0)));

    float meltField = (1.0 - dist * 0.65) * 0.50 + organic * 0.50;
    float threshold = 1.0 - clamp(progress, 0.0, 1.0) * 1.18;
    float frostMask = smoothstep(threshold - 0.10, threshold + 0.08, meltField);

    float edgeBand = smoothstep(0.0, 0.18, frostMask) * (1.0 - smoothstep(0.72, 1.0, frostMask));
    half3 frostTint = isDark > 0.5
        ? half3(0.11h, 0.135h, 0.19h)
        : half3(0.895h, 0.925h, 0.965h);
    half3 amberEdge = half3(0.91h, 0.69h, 0.35h);

    half3 frosted = mix(unpremul * 0.10h + frostTint * 0.90h, frostTint, 0.72h);
    // 细微冰晶冷银折光粒子
    float crystal = smoothstep(0.76, 0.98, echoSmoothNoise(uv * 42.0)) * (1.0 - frostMask);
    frosted += (isDark > 0.5 ? half3(0.18h, 0.24h, 0.34h) : half3(0.12h, 0.14h, 0.18h)) * half(crystal * 0.35);
    half3 blended = mix(frosted, unpremul, half(frostMask));
    blended += amberEdge * half(edgeBand * 0.28 * (1.0 - step(0.98, progress)));

    // 严格重新预乘 Alpha
    return half4(clamp(blended, 0.0h, 1.0h) * original.a, original.a);
}

/// 着色器 3：DarkroomDevelop — 暗房照片银盐颗粒显色（严格遵守 Premultiplied Alpha）
[[ stitchable ]] half4 darkroomDevelop(
    float2 position,
    half4 color,
    float progress
) {
    if (color.a <= 0.001h) {
        return half4(0.0h);
    }
    half3 unpremul = clamp(color.rgb / color.a, 0.0h, 1.0h);
    float p = clamp(progress, 0.0, 1.0);
    half luma = dot(unpremul, half3(0.299h, 0.587h, 0.114h));
    half3 silverHalide = half3(luma * 0.97h, luma * 0.96h, luma * 0.93h);

    float grain = (echoHash21(floor(position * 0.75)) - 0.5) * 0.14 * (1.0 - p);
    half3 mono = clamp(silverHalide + half(grain), 0.0h, 1.0h);
    half3 developed = mix(mono, unpremul, half(smoothstep(0.08, 1.0, p)));

    return half4(clamp(developed, 0.0h, 1.0h) * color.a, color.a);
}
