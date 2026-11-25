import SwiftUI

/// 三枚 Metal 着色器的 SwiftUI 优雅封装（自动尊重系统「减弱动态效果」与温控降级）
public extension View {
    /// 沉封入水光学折射波纹
    func echoWaterRipple(
        origin: CGPoint,
        elapsed: TimeInterval,
        reduceMotion: Bool
    ) -> some View {
        let active = !reduceMotion && elapsed > 0.001 && elapsed < 0.75
        let isThermalConstrained = ProcessInfo.processInfo.thermalState == .serious
            || ProcessInfo.processInfo.thermalState == .critical

        return self.modifier(EchoRippleModifier(
            origin: origin,
            elapsed: elapsed,
            enabled: active && !isThermalConstrained
        ))
    }

    /// 拂霜开封有机融冰遮罩
    func echoFrostDissolve(
        size: CGSize,
        touchPoint: CGPoint,
        progress: Double,
        isDark: Bool,
        reduceMotion: Bool
    ) -> some View {
        self.modifier(EchoFrostModifier(
            size: size,
            touchPoint: touchPoint,
            progress: progress,
            isDark: isDark,
            reduceMotion: reduceMotion
        ))
    }

    /// 暗房照片显色过渡
    func echoDarkroomDevelop(
        progress: Double,
        reduceMotion: Bool
    ) -> some View {
        self.modifier(EchoDarkroomModifier(progress: progress, reduceMotion: reduceMotion))
    }
}

private struct EchoRippleModifier: ViewModifier {
    let origin: CGPoint
    let elapsed: TimeInterval
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.distortionEffect(
                ShaderLibrary.echoRipple(
                    .float2(origin),
                    .float(elapsed),
                    .float(6.5),
                    .float(18.0),
                    .float(4.5),
                    .float(420.0)
                ),
                maxSampleOffset: CGSize(width: 10, height: 10)
            )
        } else {
            content
        }
    }
}

private struct EchoFrostModifier: ViewModifier {
    let size: CGSize
    let touchPoint: CGPoint
    let progress: Double
    let isDark: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        if reduceMotion {
            content
                .blur(radius: max(0, (1.0 - progress) * 14))
                .opacity(0.25 + progress * 0.75)
        } else if progress < 0.995 {
            content.layerEffect(
                ShaderLibrary.frostDissolve(
                    .float2(max(size.width, 1), max(size.height, 1)),
                    .float2(touchPoint),
                    .float(progress),
                    .float(isDark ? 1.0 : 0.0)
                ),
                maxSampleOffset: .zero
            )
        } else {
            content
        }
    }
}

private struct EchoDarkroomModifier: ViewModifier {
    let progress: Double
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        if reduceMotion {
            content.saturation(progress)
        } else if progress < 0.995 {
            content.colorEffect(ShaderLibrary.darkroomDevelop(.float(progress)))
        } else {
            content
        }
    }
}
