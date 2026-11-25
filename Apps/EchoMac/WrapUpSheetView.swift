import EchoCore
import SwiftUI

/// 8 秒「收工留话」面板（P1-09 修复：界面标题用现代黑体，历史引言用宋体）
struct WrapUpSheetView: View {
    @Bindable var model: EchoAppModel
    let palette: EchoPalette
    let onDone: () -> Void

    @State private var stoppedAt = ""
    @State private var tomorrowFirst = ""
    @State private var selectedRepoId: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("收工留一句")
                    .font(EchoTypography.presentTitle(19))
                    .foregroundStyle(palette.inkPresent)
                Spacer()
                Button("返回") { onDone() }
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkSecondary)
                    .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("停在哪了？")
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkSecondary)
                TextField("比如：卡在 OAuth 刷新竞态，测了一半", text: $stoppedAt)
                    .textFieldStyle(.plain)
                    .font(EchoTypography.presentBody(14))
                    .padding(12)
                    .echoPaperCard(palette: palette, cornerRadius: 14)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("明天先做什么？（选填）")
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkSecondary)
                TextField("比如：先看 auth/token.ts 第 80 行", text: $tomorrowFirst)
                    .textFieldStyle(.plain)
                    .font(EchoTypography.presentBody(14))
                    .padding(12)
                    .echoPaperCard(palette: palette, cornerRadius: 14)
            }

            if !model.repoStatuses.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("关联仓库现场")
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(model.repoStatuses) { status in
                                let picked = selectedRepoId == status.id
                                Button(status.repo.displayName) {
                                    selectedRepoId = status.id
                                }
                                .font(EchoTypography.caption(12))
                                .foregroundStyle(picked ? palette.inkPresent : palette.inkSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(picked ? palette.amberSoft : palette.hairline))
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            Button {
                let parts = [stoppedAt, tomorrowFirst]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                let combined = parts.joined(separator: "；明天先：")
                let repo = model.repoStatuses.first { $0.id == selectedRepoId } ?? model.repoStatuses.first
                Task {
                    await model.writeWrapUpHandoff(note: combined, repoStatus: repo)
                    onDone()
                }
            } label: {
                Text("留给明早的自己 ⏎")
                    .font(EchoTypography.caption(14).weight(.semibold))
                    .foregroundStyle(palette.amber)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .echoLiquidGlass(in: Capsule(), tint: palette.amber.opacity(0.14), palette: palette)
            }
            .buttonStyle(.plain)
            .disabled(stoppedAt.trimmingCharacters(in: .whitespaces).isEmpty && tomorrowFirst.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(22)
        .onAppear {
            selectedRepoId = model.repoStatuses.first?.id
        }
    }
}
