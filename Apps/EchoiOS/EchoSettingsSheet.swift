import EchoCore
import SwiftUI

/// 统一「设置」面板：外观 + AI 助手 + 第二大脑知识库同步 + 使用习惯 + 免费导出
struct EchoSettingsSheet: View {
    @Bindable var model: EchoAppModel
    let palette: EchoPalette
    var onOpenGuide: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var llmEnabled: Bool = false
    @State private var llmBaseURL: String = ""
    @State private var llmModelName: String = ""
    @State private var llmAPIKey: String = ""

    @State private var brainEnabled: Bool = false
    @State private var brainBaseURL: String = ""
    @State private var brainToken: String = ""
    @State private var brainAutoSync: Bool = true
    @State private var brainSaveCard: Bool = false

    @State private var exportedEventsFileURL: URL? = nil
    @State private var savedToast = false
    @State private var brainSavedToast = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("主题外观", selection: Binding(
                        get: { model.appearancePreference },
                        set: { model.setAppearance($0) }
                    )) {
                        ForEach(EchoAppearancePreference.allCases) { pref in
                            Text(pref.rawValue).tag(pref)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("外观")
                } footer: {
                    Text("默认使用「曜石深空」深色主题，也可随时切换纯净「冷瓷浅灰」。")
                }

                Section {
                    Toggle("连接我的第二大脑", isOn: $brainEnabled)
                        .tint(palette.amber)

                    if brainEnabled {
                        TextField("网关地址（https://wenjian.leoyuan.top）", text: $brainBaseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(EchoTypography.monoScale(13))

                        SecureField("设备令牌（安全存在本机钥匙串）", text: $brainToken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(EchoTypography.monoScale(13))

                        Toggle("记录结果后自动沉淀为长期记忆", isOn: $brainAutoSync)
                            .tint(palette.amber)

                        Toggle("同时自动生成第二大脑知识卡", isOn: $brainSaveCard)
                            .tint(palette.amber)

                        HStack(spacing: 12) {
                            Button {
                                persistSecondBrain()
                                withAnimation(EchoMotion.micro) { brainSavedToast = true }
                                Task {
                                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                                    brainSavedToast = false
                                }
                            } label: {
                                Text(brainSavedToast ? "已保存" : "保存第二大脑")
                                    .font(EchoTypography.caption(13).weight(.semibold))
                                    .foregroundStyle(palette.amber)
                            }

                            Spacer()

                            Button {
                                persistSecondBrain()
                                Task { await model.testSecondBrainConnection() }
                            } label: {
                                if model.isTestingSecondBrain {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Text("测试第二大脑")
                                        .font(EchoTypography.caption(13).weight(.medium))
                                }
                            }
                            .disabled(model.isTestingSecondBrain || brainBaseURL.trimmingCharacters(in: .whitespaces).isEmpty || brainToken.trimmingCharacters(in: .whitespaces).isEmpty)
                        }

                        if let health = model.secondBrainHealth {
                            Label(
                                health.message,
                                systemImage: health.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                            )
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(health.ok ? Color.green : Color.orange)
                        }
                    }
                } header: {
                    Text("第二大脑（Mac mini 资料库）")
                } footer: {
                    Text("开启后，在「问回声」里可同时检索你的第二大脑资料与知识卡，并联合分析个人记忆规律。只有你亲手打开并记录结果的回声才会沉淀过去，未到期的回声绝不提前上传。")
                }

                Section {
                    Toggle("启用 AI 助手（自定义接口）", isOn: $llmEnabled)
                        .tint(palette.amber)

                    if llmEnabled {
                        TextField("接口地址（如 https://cliproxy.leoyuan.top/v1）", text: $llmBaseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(EchoTypography.monoScale(13))

                        TextField("模型名称（如 gemini-4-hydrogen-xhigh）", text: $llmModelName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(EchoTypography.monoScale(13))

                        SecureField("API Key（安全存在本机钥匙串）", text: $llmAPIKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(EchoTypography.monoScale(13))

                        HStack(spacing: 12) {
                            Button {
                                persistLLM()
                                withAnimation(EchoMotion.micro) { savedToast = true }
                                Task {
                                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                                    savedToast = false
                                }
                            } label: {
                                Text(savedToast ? "已保存" : "保存配置")
                                    .font(EchoTypography.caption(13).weight(.semibold))
                                    .foregroundStyle(palette.amber)
                            }

                            Spacer()

                            Button {
                                persistLLM()
                                Task { await model.testLLMConnection() }
                            } label: {
                                if model.isTestingLLM {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Text("测试连接")
                                        .font(EchoTypography.caption(13).weight(.medium))
                                }
                            }
                            .disabled(model.isTestingLLM || llmBaseURL.trimmingCharacters(in: .whitespaces).isEmpty || llmAPIKey.trimmingCharacters(in: .whitespaces).isEmpty)
                        }

                        if let result = model.llmTestResult {
                            Label(
                                result.message,
                                systemImage: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                            )
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(result.ok ? Color.green : Color.orange)
                        }
                    }
                } header: {
                    Text("AI 助手")
                } footer: {
                    Text("不开启 AI 也能完全离线使用。开启后可自动帮你提炼标题与提醒日期、按意思搜索过去的记录，并联合第二大脑分析你的判断习惯。")
                }

                Section("新手帮助") {
                    Button {
                        onOpenGuide?()
                    } label: {
                        Label("30 秒新手使用指引", systemImage: "book.pages")
                            .foregroundStyle(palette.amber)
                    }
                }

                Section("使用习惯") {
                    Toggle("打开回声时跳过擦霜直接看", isOn: Binding(
                        get: { model.prefersQuickUnseal },
                        set: { model.setQuickUnseal($0) }
                    ))
                    .tint(palette.amber)

                    Toggle("提前开启全部进阶玩法（小约定 / 分享卡）", isOn: Binding(
                        get: { model.unlockAllProgressiveFeatures },
                        set: { model.setUnlockAllProgressive($0) }
                    ))
                    .tint(palette.amber)
                }

                Section("备份与导出（永久免费）") {
                    Button("导出全部记录（.zip）") {
                        Task {
                            if let zipURL = await model.exportFullArchiveZip() {
                                exportedEventsFileURL = zipURL
                            }
                        }
                    }
                    if let url = exportedEventsFileURL {
                        ShareLink(
                            item: url,
                            subject: Text("回声（Echo）全部记录备份"),
                            message: Text("包含你的所有历史记录与附件。")
                        ) {
                            Label("保存到「文件」或分享", systemImage: "square.and.arrow.up")
                                .foregroundStyle(palette.amber)
                        }
                    }
                }

                Section("本机记录") {
                    HStack {
                        Text("回看帮到我的次数")
                        Spacer()
                        Text("\(model.ledger.northStarHelpCount)")
                            .font(EchoTypography.monoScale(14))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    HStack {
                        Text("已保存回声总数")
                        Spacer()
                        Text("\(model.ledger.echoes.values.filter { !$0.isOnboardingDemo }.count)")
                            .font(EchoTypography.monoScale(14))
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        persistLLM()
                        persistSecondBrain()
                        dismiss()
                    }
                }
            }
            .onAppear {
                llmEnabled = model.llmConfig.isEnabled
                llmBaseURL = model.llmConfig.baseURL
                llmModelName = model.llmConfig.model
                llmAPIKey = model.llmAPIKey

                brainEnabled = model.secondBrainConfig.isEnabled
                brainBaseURL = model.secondBrainConfig.baseURL
                brainToken = model.secondBrainToken
                brainAutoSync = model.secondBrainConfig.autoSyncVerifiedMemories
                brainSaveCard = model.secondBrainConfig.saveAsKnowledgeCard
            }
        }
        .preferredColorScheme(model.appearancePreference.preferredColorScheme)
    }

    private func persistLLM() {
        let updated = CustomLLMConfig(
            isEnabled: llmEnabled,
            baseURL: llmBaseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            model: llmModelName.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        model.saveLLMSettings(config: updated, apiKey: llmAPIKey)
    }

    private func persistSecondBrain() {
        let updated = SecondBrainConfig(
            isEnabled: brainEnabled,
            baseURL: brainBaseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            autoSyncVerifiedMemories: brainAutoSync,
            saveAsKnowledgeCard: brainSaveCard
        )
        model.saveSecondBrainSettings(config: updated, token: brainToken)
    }
}
