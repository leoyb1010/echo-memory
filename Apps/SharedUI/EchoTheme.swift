import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// 外观模式：默认「曜石深空」旗舰暗色（彻底告别米黄色），支持切换「冷瓷浅灰」与「跟随系统」
public enum EchoAppearancePreference: String, CaseIterable, Sendable, Identifiable {
    case obsidian = "曜石深空"
    case ceramic = "冷瓷浅灰"
    case system = "跟随系统"

    public var id: String { rawValue }

    public var preferredColorScheme: ColorScheme? {
        switch self {
        case .obsidian: return .dark
        case .ceramic: return .light
        case .system: return nil
        }
    }
}

/// 「曜石静夜 × 冷瓷建筑」精密声学仪器设计系统（双时空字体：黑体现在 / 宋体过去 + 立体高光卡片 + Liquid Glass）
public struct EchoPalette: Sendable {
    public let canvas: Color
    public let canvasZenith: Color
    public let ambientGlow: Color
    public let surface: Color
    public let surfaceElevated: Color
    public let inkPresent: Color
    public let inkPast: Color
    public let inkSecondary: Color
    public let hairline: Color
    public let specularRimTop: Color
    public let amber: Color
    public let amberSoft: Color
    public let frostBase: Color
    public let ctaFill: Color
    public let ctaInk: Color
    public let isNightDrift: Bool
    public let isDarkSurface: Bool

    public static func resolve(
        colorScheme: ColorScheme,
        preference: EchoAppearancePreference = .obsidian,
        now: Date = Date(),
        forceNightDrift: Bool = false
    ) -> EchoPalette {
        let useDark: Bool = {
            if forceNightDrift { return true }
            switch preference {
            case .obsidian: return true
            case .ceramic: return false
            case .system:
                let hour = Calendar.current.component(.hour, from: now)
                return colorScheme == .dark || (hour >= 22 || hour < 3)
            }
        }()

        if useDark {
            // 曜石静夜（Obsidian Studio）：纯粹深空黑曜石 + 阳极钛灰浮雕卡 + 星尘香槟金脉冲
            return EchoPalette(
                canvas: Color(red: 0.031, green: 0.035, blue: 0.047),            // #08090C 深空黑曜石
                canvasZenith: Color(red: 0.067, green: 0.078, blue: 0.110),      // #11141C 极微冷星夜顶光
                ambientGlow: Color(red: 0.910, green: 0.690, blue: 0.349).opacity(0.11),
                surface: Color(red: 0.082, green: 0.094, blue: 0.125),           // #151820 阳极钛灰卡面
                surfaceElevated: Color(red: 0.106, green: 0.122, blue: 0.165),   // #1B1F2A 高亮焦点卡面
                inkPresent: Color(red: 0.961, green: 0.969, blue: 0.980),        // #F5F7FA 极净冷瓷白
                inkPast: Color(red: 0.898, green: 0.914, blue: 0.945),           // #E5E9F1 宋体冷银白
                inkSecondary: Color(red: 0.549, green: 0.584, blue: 0.659),      // #8C95A8 钛银灰
                hairline: Color.white.opacity(0.085),
                specularRimTop: Color.white.opacity(0.17),
                amber: Color(red: 0.910, green: 0.690, blue: 0.349),             // #E8B059 星尘香槟金
                amberSoft: Color(red: 0.910, green: 0.690, blue: 0.349).opacity(0.16),
                frostBase: Color(red: 0.110, green: 0.129, blue: 0.176),
                ctaFill: Color(red: 0.961, green: 0.969, blue: 0.980),           // 高对比实心白瓷主按钮
                ctaInk: Color(red: 0.039, green: 0.047, blue: 0.067),            // 按钮深墨字
                isNightDrift: forceNightDrift,
                isDarkSurface: true
            )
        }

        // 冷瓷建筑（Ceramic Studio）：纯正冷银灰画廊底 + 立体纯白瓷卡，彻底摒弃发黄米色
        return EchoPalette(
            canvas: Color(red: 0.945, green: 0.953, blue: 0.965),                // #F1F3F6 纯净冷银灰
            canvasZenith: Color(red: 0.906, green: 0.922, blue: 0.949),          // #E7EBF2 微冷天光
            ambientGlow: Color(red: 0.773, green: 0.506, blue: 0.141).opacity(0.085),
            surface: Color.white,                                                // #FFFFFF 立体纯白瓷面
            surfaceElevated: Color.white,
            inkPresent: Color(red: 0.051, green: 0.067, blue: 0.094),            // #0D1118 深曜墨
            inkPast: Color(red: 0.102, green: 0.125, blue: 0.173),               // #1A202C 建筑深灰
            inkSecondary: Color(red: 0.392, green: 0.431, blue: 0.510),          // #646E82 石板灰
            hairline: Color(red: 0.059, green: 0.090, blue: 0.165).opacity(0.09),
            specularRimTop: Color.white.opacity(0.95),
            amber: Color(red: 0.773, green: 0.506, blue: 0.141),                 // #C58124 拉丝古铜金
            amberSoft: Color(red: 0.773, green: 0.506, blue: 0.141).opacity(0.12),
            frostBase: Color(red: 0.910, green: 0.933, blue: 0.965),
            ctaFill: Color(red: 0.067, green: 0.082, blue: 0.118),               // 高对比深曜墨主按钮
            ctaInk: Color.white,
            isNightDrift: false,
            isDarkSurface: false
        )
    }
}

/// 严格双时空排版：
/// - 过去的原话、昨日留话：宋体（无 Songti SC 时回退 New York 衬线体）
/// - 当下界面、标题、按钮与正在输入的文字：现代无衬线黑体（苹方 / SF Pro）
/// - 日期、倍率、时间刻度：等宽数字（SF Mono）
public enum EchoTypography {
    private static let hasSongti: Bool = {
        #if canImport(UIKit)
        return UIFont(name: "Songti SC", size: 17) != nil
        #elseif canImport(AppKit)
        return NSFont(name: "Songti SC", size: 17) != nil
        #else
        return false
        #endif
    }()

    public static func pastHero(_ size: CGFloat = 28) -> Font {
        hasSongti
            ? .custom("Songti SC", size: size, relativeTo: .title2)
            : .system(size: size, weight: .regular, design: .serif)
    }

    public static func pastBody(_ size: CGFloat = 19) -> Font {
        hasSongti
            ? .custom("Songti SC", size: size, relativeTo: .body)
            : .system(size: size, weight: .regular, design: .serif)
    }

    public static func presentHero(_ size: CGFloat = 28) -> Font {
        .system(size: size, weight: .semibold, design: .default)
    }

    public static func presentTitle(_ size: CGFloat = 20) -> Font {
        .system(size: size, weight: .semibold, design: .default)
    }

    public static func presentBody(_ size: CGFloat = 16) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }

    public static func caption(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }

    public static func monoGauge(_ size: CGFloat = 24) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }

    public static func monoScale(_ size: CGFloat = 12) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }
}

public enum EchoMotion {
    public static let micro = Animation.snappy(duration: 0.16, extraBounce: 0)
    public static let responsive = Animation.spring(response: 0.28, dampingFraction: 0.88)
    public static let fluid = Animation.spring(response: 0.42, dampingFraction: 0.84)
    public static let weighted = Animation.spring(response: 0.56, dampingFraction: 0.72)
}

/// 精密立体卡片材质：顶部高光折边 + 轻微金属梯度 + 真实层次投影，告别平面发灰发闷
public struct PaperCardModifier: ViewModifier {
    let palette: EchoPalette
    let cornerRadius: CGFloat
    let accentBorder: Bool

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let borderGradient = LinearGradient(
            colors: accentBorder
                ? [palette.amber.opacity(0.62), palette.amber.opacity(0.18)]
                : [palette.specularRimTop, palette.hairline],
            startPoint: .top,
            endPoint: .bottom
        )

        content
            .background(
                shape
                    .fill(accentBorder ? palette.surfaceElevated : palette.surface)
                    .overlay(
                        shape.strokeBorder(borderGradient, lineWidth: accentBorder ? 1.0 : 0.75)
                    )
                    .shadow(
                        color: palette.isDarkSurface
                            ? Color.black.opacity(accentBorder ? 0.52 : 0.36)
                            : Color(red: 0.06, green: 0.09, blue: 0.16).opacity(accentBorder ? 0.09 : 0.055),
                        radius: accentBorder ? 20 : 14,
                        x: 0,
                        y: accentBorder ? 10 : 6
                    )
            )
    }
}

/// 仅用于悬浮导航栏、底部声学控制台、Mac 快捷输入条与关键触控钮
public struct EchoLiquidGlassModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S
    let tint: Color?
    let interactive: Bool
    let fallbackSurface: Color
    let hairline: Color

    private var resolvedGlass: Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }

    public func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(
                    shape
                        .fill(fallbackSurface)
                        .overlay(shape.strokeBorder(hairline, lineWidth: 0.75))
                )
        } else {
            content.glassEffect(resolvedGlass, in: shape)
        }
    }
}

public extension View {
    func echoPaperCard(
        palette: EchoPalette,
        cornerRadius: CGFloat = 24,
        accentBorder: Bool = false
    ) -> some View {
        modifier(PaperCardModifier(palette: palette, cornerRadius: cornerRadius, accentBorder: accentBorder))
    }

    func echoLiquidGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = true,
        palette: EchoPalette
    ) -> some View {
        modifier(EchoLiquidGlassModifier(
            shape: shape,
            tint: tint,
            interactive: interactive,
            fallbackSurface: palette.surfaceElevated,
            hairline: palette.hairline
        ))
    }
}

public extension Color {
    init(echoHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

/// 深邃建筑光场背景（顶光微梯度 + 归来时的极克制香槟金呼吸光晕）
public struct EchoBreathableBackdrop: View {
    let palette: EchoPalette
    let hasArrival: Bool

    public init(palette: EchoPalette, hasArrival: Bool = false) {
        self.palette = palette
        self.hasArrival = hasArrival
    }

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [palette.canvasZenith, palette.canvas, palette.canvas],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            if hasArrival {
                RadialGradient(
                    colors: [palette.ambientGlow, .clear],
                    center: UnitPoint(x: 0.5, y: 0.16),
                    startRadius: 12,
                    endRadius: 360
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        }
    }
}
