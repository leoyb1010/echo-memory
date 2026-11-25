import AppKit
import EchoCore
import SwiftUI

@main
struct EchoMacApp: App {
    @State private var model = EchoAppModel()
    @State private var quickBar = QuickInputBarController()

    var body: some Scene {
        MenuBarExtra {
            MenuBarDashboardView(
                model: model,
                onOpenQuickBar: { quickBar.toggle(model: model) }
            )
            .task {
                quickBar.registerSystemGlobalHotKey(model: model)
                if !model.isLoaded {
                    await model.bootstrap()
                }
            }
        } label: {
            Image(systemName: model.macArrivedEchoes.isEmpty ? "dot.radiowaves.left.and.right" : "dot.radiowaves.up.forward")
                .symbolRenderingMode(.hierarchical)
                .accessibilityLabel(model.macArrivedEchoes.isEmpty ? "回声" : "回声 · 有新回声归来")
                .task {
                    quickBar.registerSystemGlobalHotKey(model: model)
                    if !model.isLoaded {
                        await model.bootstrap()
                    }
                }
        }
        .menuBarExtraStyle(.window)

        Window("回声 · 周日收口与回声镜", id: "sunday-studio") {
            SundayReviewWindowView(
                model: model,
                onOpenQuickBar: { quickBar.toggle(model: model) }
            )
            .frame(minWidth: 840, minHeight: 580)
            .task {
                quickBar.registerSystemGlobalHotKey(model: model)
                if !model.isLoaded {
                    await model.bootstrap()
                }
            }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("唤起极速输入条") {
                    quickBar.toggle(model: model)
                }
                .keyboardShortcut("e", modifiers: [.option, .command])
            }
        }
    }
}
