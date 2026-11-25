import SwiftUI

/// iPhone Duo 三态物理姿态（融合 iOS 27.1+ 原生 `DeviceHinge` 铰链传感器 + 自适应宽屏尺寸类）
public enum EchoDuoPosture: Equatable, Sendable {
    /// 折叠外屏 / 常规单手直板 iPhone
    case foldedCompact
    /// 展开宽屏（时空对开本双栏，避开垂直中轴折痕）
    case unfoldedSpread
    /// 半折立式桌面态（`DeviceHinge.Status.partiallyOpen`，上屏纯净展示 + 下屏触控底座）
    case tabletopHalfFold

    public var label: String {
        switch self {
        case .foldedCompact: return "单屏"
        case .unfoldedSpread: return "对开双栏"
        case .tabletopHalfFold: return "半折桌面"
        }
    }
}

/// iPhone Duo 真实物理屏幕几何与折痕定位（自动消除右侧状态栏安全区偏移，将折痕中轴精确对齐屏幕物理 50%）
public struct DuoHingeMetrics: Equatable, Sendable {
    public var safeSize: CGSize
    public var leadingInset: CGFloat
    public var trailingInset: CGFloat
    public var topInset: CGFloat
    public var bottomInset: CGFloat

    public init(
        safeSize: CGSize = CGSize(width: 393, height: 852),
        leadingInset: CGFloat = 0,
        trailingInset: CGFloat = 0,
        topInset: CGFloat = 0,
        bottomInset: CGFloat = 0
    ) {
        self.safeSize = safeSize
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
        self.topInset = topInset
        self.bottomInset = bottomInset
    }

    public init(proxy: GeometryProxy) {
        self.safeSize = proxy.size
        self.leadingInset = proxy.safeAreaInsets.leading
        self.trailingInset = proxy.safeAreaInsets.trailing
        self.topInset = proxy.safeAreaInsets.top
        self.bottomInset = proxy.safeAreaInsets.bottom
    }

    /// 含系统安全区在内的完整物理屏幕尺寸（如 iPhone Duo 内屏横屏 951×669pt、竖屏 669×951pt、外屏 466×678pt）
    public var fullSize: CGSize {
        CGSize(
            width: safeSize.width + leadingInset + trailingInset,
            height: safeSize.height + topInset + bottomInset
        )
    }

    /// 展开对开态时，左书页在安全区坐标系内的精确宽度，确保 28pt 折痕中轴精准落于物理屏幕 50% 处
    public func verticalCreaseLeftWidth(gutterWidth: CGFloat = 28) -> CGFloat {
        let physicalMidX = fullSize.width / 2.0
        let availableLeft = physicalMidX - leadingInset - gutterWidth / 2.0
        let maxAllowed = max(220, safeSize.width - gutterWidth - 260)
        return min(maxAllowed, max(240, availableLeft))
    }

    /// 半折桌面态时，上半屏在安全区坐标系内的精确高度，确保水平折痕安全带精准落于物理屏幕 50% 处
    public func horizontalCreaseTopHeight(gutterHeight: CGFloat = 28) -> CGFloat {
        let physicalMidY = fullSize.height / 2.0
        let availableTop = physicalMidY - topInset - gutterHeight / 2.0
        let maxAllowed = max(200, safeSize.height - gutterHeight - 200)
        return min(maxAllowed, max(200, availableTop))
    }
}

public struct DuoHingeSnapshot: Equatable, Sendable {
    public var isPartiallyOpen: Bool = false
    public var isFullyOpen: Bool = false
    public var isClosed: Bool = false
    public var angleDegrees: Double = 180
    public var hasHardwareHinge: Bool = false

    public func resolvePosture(
        fullSize: CGSize,
        horizontalSizeClass: UserInterfaceSizeClass?
    ) -> EchoDuoPosture {
        let isPortrait = fullSize.height > fullSize.width
        // 1. 竖屏半折立式桌面态（铰链水平，55°–155°）：上半屏立式画廊/夜航时钟 + 下半屏桌面声学底座
        if isPartiallyOpen && isPortrait && angleDegrees >= 55 && angleDegrees <= 155 && fullSize.height >= 600 {
            return .tabletopHalfFold
        }
        // 2. 横屏展开内屏对开本（铰链垂直，含 180° 平摊与 130° 手持微折书本态，左右双栏严格避开垂直物理折痕）
        if !isPortrait && (horizontalSizeClass == .regular || fullSize.width >= 620) {
            return .unfoldedSpread
        }
        // 3. 折叠外屏 / 常规单手 iPhone / 竖屏平摊画廊单栏
        return .foldedCompact
    }
}

/// iOS 27.1+ 原生 `onHingeChange` 修饰器安全封装（向后兼容 iOS 26.0–27.0）
private struct DuoHingeObserverModifier: ViewModifier {
    @Binding var snapshot: DuoHingeSnapshot

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange(isEnabled: true) { _, newContext in
                guard let hinge = newContext.hinge else {
                    snapshot.hasHardwareHinge = false
                    snapshot.isPartiallyOpen = false
                    return
                }
                snapshot.hasHardwareHinge = true
                snapshot.angleDegrees = hinge.angle.degrees
                snapshot.isClosed = (hinge.status == .closed)
                snapshot.isPartiallyOpen = (hinge.status == .partiallyOpen)
                snapshot.isFullyOpen = (hinge.status == .fullyOpen)
            }
        } else {
            content
        }
    }
}

public extension View {
    func observeDuoHinge(_ snapshot: Binding<DuoHingeSnapshot>) -> some View {
        modifier(DuoHingeObserverModifier(snapshot: snapshot))
    }
}

/// 折痕中轴呼吸分割带（精确对齐 iPhone Duo 物理铰链，支持垂直书脊与水平桌面折痕）
public struct DuoCreaseGutter: View {
    let palette: EchoPalette
    let angleDegrees: Double
    var axis: Axis = .vertical

    public var body: some View {
        let shadowIntensity = max(0.03, min(0.16, (180.0 - angleDegrees) / 90.0 * 0.12 + 0.04))
        if axis == .vertical {
            ZStack {
                LinearGradient(
                    colors: [.clear, palette.inkPresent.opacity(shadowIntensity), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 0.5)
            }
            .frame(width: 28)
            .ignoresSafeArea(edges: .vertical)
            .allowsHitTesting(false)
        } else {
            ZStack {
                LinearGradient(
                    colors: [.clear, palette.inkPresent.opacity(shadowIntensity), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.5)
            }
            .frame(height: 28)
            .ignoresSafeArea(edges: .horizontal)
            .allowsHitTesting(false)
        }
    }
}
