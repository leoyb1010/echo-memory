import EchoCore
import SwiftUI

/// 30 秒看懂「回声」：4 页可视化新手指引（曜石深空 / 冷瓷双适配 + iPhone Duo 展开态居中画廊 + 一键投放可立即体验的回声）
struct EchoGuideSheet: View {
    @Bindable var model: EchoAppModel
    let palette: EchoPalette
    let onFinishAndTryDemo: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var currentPage: Int = 0

    private let totalPages = 4

    var body: some View {
        ZStack {
            EchoBreathableBackdrop(palette: palette, hasArrival: currentPage == 0 || currentPage == 3)

            VStack(spacing: 0) {
                // 顶部栏：进度标识 + 跳过
                HStack {
                    Text("新手指引 · \(currentPage + 1) / \(totalPages)")
                        .font(EchoTypography.monoScale(11))
                        .tracking(1.4)
                        .foregroundStyle(palette.amber)
                    Spacer()
                    Button("跳过") {
                        model.markPlaybookSeen()
                        dismiss()
                    }
                    .font(EchoTypography.caption(13).weight(.medium))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .echoLiquidGlass(in: Capsule(), palette: palette)
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 8)

                // 4 页滑动卡片
                TabView(selection: $currentPage) {
                    page1Concept.tag(0)
                    page2HowToRecord.tag(1)
                    page3ThreeSpaces.tag(2)
                    page4SecondBrainAndTry.tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(maxWidth: 580)

                // 底部指示点 + 导航操作栏
                VStack(spacing: 14) {
                    HStack(spacing: 8) {
                        ForEach(0..<totalPages, id: \.self) { idx in
                            Capsule()
                                .fill(idx == currentPage ? palette.amber : palette.hairline)
                                .frame(width: idx == currentPage ? 22 : 7, height: 6)
                                .animation(EchoMotion.responsive, value: currentPage)
                        }
                    }

                    if currentPage < totalPages - 1 {
                        HStack(spacing: 12) {
                            if currentPage > 0 {
                                Button("上一步") {
                                    withAnimation(EchoMotion.fluid) { currentPage -= 1 }
                                }
                                .font(EchoTypography.presentBody(15).weight(.medium))
                                .foregroundStyle(palette.inkPresent)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 15)
                                .echoPaperCard(palette: palette, cornerRadius: 99)
                                .buttonStyle(.plain)
                            }

                            Button {
                                HapticsEngine.shared.playPlungeDetent(step: currentPage)
                                withAnimation(EchoMotion.fluid) { currentPage += 1 }
                            } label: {
                                HStack(spacing: 6) {
                                    Text("下一步")
                                        .font(EchoTypography.presentBody(16).weight(.semibold))
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(palette.ctaInk)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(palette.ctaFill, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        VStack(spacing: 10) {
                            Button {
                                HapticsEngine.shared.playWaterSink()
                                model.markPlaybookSeen()
                                dismiss()
                                onFinishAndTryDemo()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text("放一条马上能打开的示例，现在试试")
                                        .font(EchoTypography.presentBody(15).weight(.semibold))
                                }
                                .foregroundStyle(palette.ctaInk)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(palette.ctaFill, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button("我懂了，直接开始用") {
                                model.markPlaybookSeen()
                                dismiss()
                            }
                            .font(EchoTypography.caption(14).weight(.medium))
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.vertical, 6)
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: 540)
                .padding(.horizontal, 24)
                .padding(.bottom, 22)
            }
        }
        .preferredColorScheme(model.appearancePreference.preferredColorScheme)
    }

    // MARK: - 第 1 页：一句话搞懂「回声」是干嘛的

    private var page1Concept: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("回声是什么？")
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.amber)
                    Text("把此刻的判断，\n寄给未来的自己。")
                        .font(EchoTypography.presentHero(28))
                        .foregroundStyle(palette.inkPresent)
                        .lineSpacing(4)
                    Text("它不是普通记事本，而是一面「时间镜子」——帮你在几天或几个月后，亲手对照当初想得对不对。")
                        .font(EchoTypography.presentBody(15))
                        .foregroundStyle(palette.inkSecondary)
                        .lineSpacing(5)
                }

                // 可视化三步闭环图解
                HStack(spacing: 10) {
                    stepMiniCard(icon: "pencil.line", step: "1", title: "写下判断", desc: "估时 / 担心 / 决定")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary.opacity(0.5))
                    stepMiniCard(icon: "lock.fill", step: "2", title: "上锁封存", desc: "到期前绝不剧透")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary.opacity(0.5))
                    stepMiniCard(icon: "sparkles", step: "3", title: "擦开对照", desc: "看自己有没有说中", highlight: true)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("平时最适合记这 3 类话")
                        .font(EchoTypography.caption(12).weight(.medium))
                        .foregroundStyle(palette.inkSecondary)

                    examplePill(tag: "估时间", text: "「这个功能我觉得 3 天肯定能上线」→ 3 天后看有没有超期")
                    examplePill(tag: "担心", text: "「怕明天汇报效果不好」→ 1 周后回头看是不是想多了")
                    examplePill(tag: "决定", text: "「决定采用方案 B，看重长期维护」→ 1 个月后复盘")
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    // MARK: - 第 2 页：底部控制台 3 个按钮怎么用

    private var page2HowToRecord: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("第一步 · 3 秒记录")
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.amber)
                    Text("底部控制台，\n三个按钮一目了然。")
                        .font(EchoTypography.presentHero(28))
                        .foregroundStyle(palette.inkPresent)
                        .lineSpacing(4)
                    Text("写完或说完后，AI 会自动帮你猜最合适的提醒日期和标题，你只需点一下「封存到…」。")
                        .font(EchoTypography.presentBody(15))
                        .foregroundStyle(palette.inkSecondary)
                        .lineSpacing(5)
                }

                // 还原真实底部三槽控制台预览
                HStack {
                    Spacer()
                    HStack(spacing: 10) {
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(palette.inkPresent)
                            .frame(width: 44, height: 44)
                            .background(palette.hairline.opacity(0.55), in: Circle())

                        HStack(spacing: 8) {
                            AcousticGlyphView(text: "guide-dock", kind: .prediction, tint: palette.ctaInk, size: 22, isBreathing: true)
                            Text("写一句 · 长按说")
                                .font(EchoTypography.presentBody(14).weight(.semibold))
                                .foregroundStyle(palette.ctaInk)
                        }
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .background(palette.ctaFill, in: Capsule())

                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(palette.inkPresent)
                            .frame(width: 44, height: 44)
                            .background(palette.hairline.opacity(0.55), in: Circle())
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .echoPaperCard(palette: palette, cornerRadius: 99, accentBorder: true)
                    Spacer()
                }
                .padding(.vertical, 4)

                VStack(spacing: 10) {
                    buttonExplainRow(
                        icon: "camera.aperture",
                        title: "左侧相机 · 拍张照封存",
                        detail: "选一张此刻的照片一起封存，到期打开时才会慢慢显色出来。"
                    )
                    buttonExplainRow(
                        icon: "waveform",
                        title: "中间主按钮 · 轻点打字 / 长按说话",
                        detail: "轻点一下直接打字；按住不放直接口述，松手自动转成文字并保留原声。",
                        highlight: true
                    )
                    buttonExplainRow(
                        icon: "doc.on.clipboard",
                        title: "右侧剪贴板 · 一键粘贴封存",
                        detail: "在微信或网页复制了一段话，点这里直接带入封存页，不用手动粘贴。"
                    )
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    // MARK: - 第 3 页：过去 · 今天 · 未来三个页面分别干嘛

    private var page3ThreeSpaces: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("第二步 · 看懂界面")
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.amber)
                    Text("过去 · 今天 · 未来，\n三条时间线各司其职。")
                        .font(EchoTypography.presentHero(28))
                        .foregroundStyle(palette.inkPresent)
                        .lineSpacing(4)
                    Text("在 iPhone Duo 展开内屏时，左边看「过去/未来」，右边专注「今天」；合上外屏左右滑切换。")
                        .font(EchoTypography.presentBody(15))
                        .foregroundStyle(palette.inkSecondary)
                        .lineSpacing(5)
                }

                VStack(spacing: 12) {
                    spaceCard(
                        badge: "未来",
                        icon: "lock.fill",
                        title: "封存中的回声",
                        desc: "所有还没到期的想法都安静锁在这里，防止提前偷看破坏惊喜。真想提前看？长按卡片 3 秒即可打开。"
                    )
                    spaceCard(
                        badge: "今天",
                        icon: "sparkles",
                        title: "到期回来的主角舞台",
                        desc: "到了约定的日子，卡片会在「今天」亮起。先说说现在的看法，再用手指擦开冰霜，记下「说中了 / 没说中」。",
                        highlight: true
                    )
                    spaceCard(
                        badge: "过去",
                        icon: "chart.bar.xaxis",
                        title: "你的历史判断与习惯规律",
                        desc: "记录多了之后，自动长出「估时习惯」「担心落空率」「判断准度」卡片，还能点 AI 一键分析自己的盲区。"
                    )
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    // MARK: - 第 4 页：已接通你的第二大脑 & 立刻试玩

    private var page4SecondBrainAndTry: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("第三步 · 已经为你连好")
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.amber)
                    Text("你的 AI 与第二大脑，\n已经全部就绪。")
                        .font(EchoTypography.presentHero(28))
                        .foregroundStyle(palette.inkPresent)
                        .lineSpacing(4)
                    Text("不需要任何额外配置，你现在就可以直接跨库搜索记忆，或让回声帮你把验证过的判断沉淀回 Mac mini。")
                        .font(EchoTypography.presentBody(15))
                        .foregroundStyle(palette.inkSecondary)
                        .lineSpacing(5)
                }

                VStack(spacing: 12) {
                    buttonExplainRow(
                        icon: "magnifyingglass",
                        title: "右上角 🔍 · 跨库搜记忆",
                        detail: "问一句过去的事，同时搜索「回声原话 + 你 Mac mini 第二大脑的 5 万多份资料与知识卡」。",
                        highlight: true
                    )
                    buttonExplainRow(
                        icon: "tray.and.arrow.down.fill",
                        title: "开封记录后 · 自动沉淀进第二大脑",
                        detail: "每当你擦开回声并选完结果，会自动存为第二大脑的长期语义记忆（未到期的绝不提前上传）。"
                    )
                    buttonExplainRow(
                        icon: "brain.head.profile",
                        title: "过去页 · AI × 第二大脑联合分析",
                        detail: "一键把你的判断记录和第二大脑里的项目资料交叉分析，找出你最准的直觉和最容易忽略的前提。"
                    )
                }

                HStack(spacing: 10) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.inkSecondary)
                    Text("随时可在右上角 ⚙️ 设置里切换深浅主题、调整第二大脑同步或重看这份指引。")
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                        .lineSpacing(4)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    // MARK: - 视觉子组件

    private func stepMiniCard(icon: String, step: String, title: String, desc: String, highlight: Bool = false) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(highlight ? palette.amber : palette.inkPresent)
            Text(title)
                .font(EchoTypography.caption(13).weight(.semibold))
                .foregroundStyle(palette.inkPresent)
            Text(desc)
                .font(EchoTypography.caption(11))
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .echoPaperCard(palette: palette, cornerRadius: 18, accentBorder: highlight)
    }

    private func examplePill(tag: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(tag)
                .font(EchoTypography.monoScale(10))
                .foregroundStyle(palette.amber)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(palette.amberSoft, in: Capsule())
            Text(text)
                .font(EchoTypography.caption(13))
                .foregroundStyle(palette.inkPresent)
                .lineSpacing(3)
            Spacer(minLength: 0)
        }
        .padding(14)
        .echoPaperCard(palette: palette, cornerRadius: 16)
    }

    private func buttonExplainRow(icon: String, title: String, detail: String, highlight: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(highlight ? palette.amber : palette.inkPresent)
                .frame(width: 36, height: 36)
                .background(highlight ? palette.amberSoft : palette.hairline, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(EchoTypography.presentBody(14).weight(.semibold))
                    .foregroundStyle(palette.inkPresent)
                Text(detail)
                    .font(EchoTypography.caption(13))
                    .foregroundStyle(palette.inkSecondary)
                    .lineSpacing(4)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .echoPaperCard(palette: palette, cornerRadius: 18, accentBorder: highlight)
    }

    private func spaceCard(badge: String, icon: String, title: String, desc: String, highlight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(badge)
                    .font(EchoTypography.caption(12).weight(.semibold))
                    .foregroundStyle(highlight ? palette.ctaInk : palette.inkPresent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(highlight ? palette.amber : palette.hairline, in: Capsule())
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(highlight ? palette.amber : palette.inkSecondary)
                Text(title)
                    .font(EchoTypography.presentBody(15).weight(.semibold))
                    .foregroundStyle(palette.inkPresent)
                Spacer()
            }
            Text(desc)
                .font(EchoTypography.caption(13))
                .foregroundStyle(palette.inkSecondary)
                .lineSpacing(4)
        }
        .padding(18)
        .echoPaperCard(palette: palette, cornerRadius: 20, accentBorder: highlight)
    }
}
