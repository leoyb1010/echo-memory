import EchoCore
import SwiftUI

@main
struct EchoiOSApp: App {
    @State private var model = EchoAppModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var systemColorScheme

    private var activePalette: EchoPalette {
        EchoPalette.resolve(
            colorScheme: systemColorScheme,
            preference: model.appearancePreference,
            forceNightDrift: model.forceNightDriftPreview
        )
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if !model.isLoaded {
                    EchoBreathableBackdrop(palette: activePalette)
                } else if !model.hasCompletedOnboarding {
                    First90SecondsView(model: model)
                } else {
                    RootTimelineView(model: model)
                }

                // 隐私加固：切入多任务应用切换器时自动覆盖一层静水遮罩，防止未开封与历史内容漏图
                if scenePhase != .active {
                    ZStack {
                        EchoBreathableBackdrop(palette: activePalette)
                        VStack(spacing: 14) {
                            AcousticGlyphView(
                                text: "echo-privacy-veil",
                                kind: .prediction,
                                tint: activePalette.inkSecondary,
                                size: 60
                            )
                            Text("回声")
                                .font(EchoTypography.pastBody(16))
                                .foregroundStyle(activePalette.inkSecondary)
                        }
                    }
                    .transition(.opacity)
                }
            }
            .preferredColorScheme(model.appearancePreference.preferredColorScheme)
            .animation(EchoMotion.micro, value: scenePhase)
            .task {
                await model.bootstrap()
            }
        }
    }
}
