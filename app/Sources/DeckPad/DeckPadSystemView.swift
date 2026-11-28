// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — Full Chinese System & Engine Settings Control Center for 13-inch iPad Pro
import SwiftUI

struct DeckPadSystemView: View {
    let metrics: DeckPadMetrics
    let onOpenSetup: () -> Void
    let onPairDevice: () -> Void
    let onImportPairing: () -> Void

    @EnvironmentObject var session: SessionController
    @State private var vcRuntime = VCRuntimeInstaller.shared
    @State private var hasPairing = BuiltinJIT.hasPairing
    @State private var showAdvancedEnglish = false
    @State private var steamClientInstalled = MadeiraDock.clientInstalled
    @State private var steamClientBusy = false
    @State private var steamClientStatus: String?

    // Real engine settings backed by the exact UserDefaults keys read by Madeira / Porthole
    @AppStorage(ExternalDisplay.enabledKey) private var useExternal = true
    @AppStorage(AutoLandscape.key) private var autoLandscape = true
    @AppStorage(SessionController.preciseMathKey) private var preciseMath = false
    @AppStorage(SessionController.mixAudioKey) private var mixAudio = false
    @AppStorage(SessionController.audioCushionKey) private var audioCushion = 80
    @AppStorage(TunnelManager.useLocalDevVPNKey) private var useLocalDevVPN = false
    @AppStorage(VPNGuard.askKey) private var vpnAsk = true
    @AppStorage(CellularGuard.enabledKey) private var cellularAuto = true
    @AppStorage(SessionController.dockDesktopKey) private var dockDesktop = true
    @AppStorage(SessionController.cloudDownloadKey) private var cloudDownload = true
    @AppStorage(DockOffline.savedSignInKey) private var savedSignIn = true
    @AppStorage(DockOffline.alwaysOfflineKey) private var alwaysOffline = false
    @AppStorage(ExternalLibrary.newDownloadsKey) private var newToSSD = false

    private let audioBufferOptions: [(Int, String)] = [
        (0, "关闭"),
        (40, "40 ms"),
        (80, "80 ms"),
        (160, "160 ms"),
        (300, "300 ms")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                headerSection
                statusGridSection
                vcRuntimeManagementCard
                steamClientManagementCard

                let cols = Array(repeating: GridItem(.flexible(), spacing: 18), count: metrics.isTabletWide ? 2 : 1)
                LazyVGrid(columns: cols, alignment: .leading, spacing: 18) {
                    jitConnectionCard
                    displayPerformanceCard
                    steamStorageCard
                    audioSettingsCard
                }

                advancedFooterCard
            }
            .padding(.horizontal, metrics.horizontalPadding)
            .padding(.vertical, 22)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            hasPairing = BuiltinJIT.hasPairing
            steamClientInstalled = MadeiraDock.clientInstalled
            session.refreshJIT()
        }
        .sheet(isPresented: $showAdvancedEnglish) {
            NavigationStack {
                SettingsScreen()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") { showAdvancedEnglish = false }
                                .fontWeight(.bold)
                        }
                    }
            }
            .preferredColorScheme(.dark)
        }
    }

    // MARK: - Header & Live Status Grid

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("系统与引擎设置")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("底层转译引擎：Madeira（FEX-Emu x86→ARM64 + Wine ARM64EC + DXMT/D3D12→Metal）")
                    .font(.system(size: 13))
                    .foregroundStyle(DeckPadTheme.textSecondary)
            }
            Spacer()
            HStack(spacing: 10) {
                quickChip("本机配对 (iPadOS 27+)", symbol: "link.badge.plus", tint: DeckPadTheme.indigo, action: onPairDevice)
                quickChip("导入配对文件", symbol: "doc.badge.plus", tint: DeckPadTheme.emerald, action: onImportPairing)
            }
        }
    }

    private var statusGridSection: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: metrics.isTabletWide ? 4 : 2)
        return LazyVGrid(columns: cols, spacing: 14) {
            statusTile(
                title: "JIT 即时编译",
                value: session.jitEnabled ? "已激活" : (hasPairing ? "就绪（启动自动挂载）" : "待导入配对"),
                symbol: "bolt.fill",
                tint: session.jitEnabled ? DeckPadTheme.emerald : (hasPairing ? DeckPadTheme.amber : DeckPadTheme.crimson)
            )
            statusTile(
                title: "签名布局与扩展",
                value: "\(InstallCheck.layoutTitle)（\(InstallCheck.appIDCount) 个 App ID）",
                symbol: "checkmark.seal.fill",
                tint: DeckPadTheme.cyan
            )
            statusTile(
                title: "微软 VC++ 运行库",
                value: vcRuntimeStatusText,
                symbol: "shippingbox.fill",
                tint: vcRuntime.available ? DeckPadTheme.emerald : DeckPadTheme.amber
            )
            statusTile(
                title: "物理内存与引擎",
                value: "\(Int(ProcessInfo.processInfo.physicalMemory / 1_073_741_824)) GB RAM · \(CompatEngine.id)",
                symbol: "memorychip.fill",
                tint: DeckPadTheme.indigo
            )
        }
    }

    private var vcRuntimeStatusText: String {
        if vcRuntime.available { return vcRuntime.installed ? "已安装就绪" : "已内置就绪" }
        switch vcRuntime.state {
        case .downloading(let f): return "下载中 \(Int((f * 100).rounded()))%"
        case .unpacking: return "正在解压校验..."
        case .failed: return "下载失败（点下方重试）"
        case .idle: return "未下载"
        }
    }

    // MARK: - Dedicated VC++ Runtime Card

    private var vcRuntimeManagementCard: some View {
        let state = vcRuntime.state
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: vcRuntime.available ? "checkmark.seal.fill" : "shippingbox.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(vcRuntime.available ? DeckPadTheme.emerald : DeckPadTheme.amber)
                    .frame(width: 44, height: 44)
                    .background((vcRuntime.available ? DeckPadTheme.emerald : DeckPadTheme.amber).opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("微软 Visual C++ 运行库（x64 官方组件）")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Text(vcRuntime.available
                         ? "12 个官方运行库 DLL 已校验就绪，启动 Windows / Steam 游戏时会自动加载。"
                         : "约 25 MB，直接从微软官方服务器下载并校验 SHA-256，解决绝大多数 Steam 游戏缺 DLL 闪退。")
                        .font(.system(size: 12))
                        .foregroundStyle(DeckPadTheme.textSecondary)
                }

                Spacer()

                if vcRuntime.busy {
                    ProgressView().tint(DeckPadTheme.cyan).padding(.horizontal, 12)
                } else if !vcRuntime.available {
                    Button {
                        Task { await VCRuntimeInstaller.shared.install() }
                    } label: {
                        Label("一键下载安装", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(DeckPadTheme.accentGradient, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else if vcRuntime.installed {
                    Button {
                        VCRuntimeInstaller.shared.remove()
                    } label: {
                        Label("删除并重下", systemImage: "trash")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DeckPadTheme.crimson)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(DeckPadTheme.crimson.opacity(0.14), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            switch state {
            case .downloading(let fraction):
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: fraction).tint(DeckPadTheme.cyan)
                    Text("正在从微软服务器下载：\(Int((fraction * 100).rounded()))%")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(DeckPadTheme.cyan)
                }
            case .unpacking:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(DeckPadTheme.cyan)
                    Text("正在校验 SHA-256 并提取 12 个官方 DLL...")
                        .font(.system(size: 12))
                        .foregroundStyle(DeckPadTheme.cyan)
                }
            case .failed(let message):
                Text("下载出错：\(message)（如网络受阻，请先将代理切换为「代理」模式后重试）")
                    .font(.system(size: 12))
                    .foregroundStyle(DeckPadTheme.crimson)
            case .idle:
                EmptyView()
            }
        }
        .padding(18)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
    }

    private var steamClientManagementCard: some View {
        HStack(spacing: 14) {
            Image(systemName: steamClientInstalled ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(steamClientInstalled ? DeckPadTheme.emerald : DeckPadTheme.cyan)
                .frame(width: 44, height: 44)
                .background((steamClientInstalled ? DeckPadTheme.emerald : DeckPadTheme.cyan).opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text("Steam 客户端运行组件（约 73 MB，Valve 官方）")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Text(steamClientInstalled
                     ? "Steam 客户端运行组件已安装就绪，可直接通过 Steam 模式启动游戏。"
                     : (steamClientStatus ?? "通过 Steam 启动游戏必需的基础组件，点击右侧直接从 Valve 官方下载并校验。"))
                    .font(.system(size: 12))
                    .foregroundStyle(steamClientStatus != nil && !steamClientBusy && !steamClientInstalled ? DeckPadTheme.crimson : DeckPadTheme.textSecondary)
            }

            Spacer()

            if steamClientBusy {
                ProgressView().tint(DeckPadTheme.cyan).padding(.horizontal, 12)
            } else if !steamClientInstalled {
                Button {
                    steamClientBusy = true
                    steamClientStatus = "正在从 Valve 服务器下载..."
                    Task {
                        do {
                            try await SteamRuntimeInstaller.shared.prepare(prefix: AppModel.prefix) { text in
                                Task { @MainActor in steamClientStatus = text }
                            }
                            steamClientInstalled = MadeiraDock.clientInstalled
                            steamClientStatus = steamClientInstalled ? nil : "下载结束但组件未就位，请重试。"
                        } catch {
                            steamClientStatus = "下载出错：\(ErrorText.plain(error))"
                        }
                        steamClientBusy = false
                    }
                } label: {
                    Label("一键下载安装", systemImage: "arrow.down.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(DeckPadTheme.accentGradient, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Text("已就绪")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(DeckPadTheme.emerald)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(DeckPadTheme.emerald.opacity(0.16), in: Capsule())
            }
        }
        .padding(18)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
    }

    // MARK: - Chinese Settings Cards

    private var jitConnectionCard: some View {
        settingsCard(title: "JIT 与网络连接", symbol: "bolt.horizontal.fill", tint: DeckPadTheme.cyan) {
            toggleSetting(
                title: "改用 LocalDevVPN 激活 JIT",
                subtitle: "免费 Apple ID 强烈建议开启。开启后在启动游戏前打开 App Store 免费的 LocalDevVPN 即可挂载 JIT。",
                isOn: $useLocalDevVPN
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            toggleSetting(
                title: "启动前询问是否暂停个人 VPN",
                subtitle: "iPadOS 同时只允许一个 VPN 通道；开启后若检测到代理冲突会先弹窗提示。",
                isOn: $vpnAsk
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            toggleSetting(
                title: "自动管理蜂窝数据连接",
                subtitle: "防止蜂窝网络干扰本地回环调试隧道。",
                isOn: $cellularAuto
            )
        }
    }

    private var displayPerformanceCard: some View {
        settingsCard(title: "显示与画面性能", symbol: "display", tint: DeckPadTheme.indigo) {
            toggleSetting(
                title: "启动游戏时自动横屏",
                subtitle: "适配 13 英寸 iPad Pro 横屏大视野体验。",
                isOn: $autoLandscape
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            toggleSetting(
                title: "支持外接显示器输出",
                subtitle: "通过 USB-C 连接外接屏幕时将游戏画面输出到外屏。",
                isOn: $useExternal
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            toggleSetting(
                title: "精确浮点计算模式",
                subtitle: "关闭可获得更高帧率；仅当个别老游戏物理/碰撞异常时开启。",
                isOn: $preciseMath
            )
        }
    }

    private var steamStorageCard: some View {
        settingsCard(title: "Steam 与本地存储", symbol: "externaldrive.fill", tint: DeckPadTheme.emerald) {
            toggleSetting(
                title: "自动同步 Steam 云存档",
                subtitle: "启动和退出 Steam 游戏时同步云端进度。",
                isOn: $cloudDownload
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            toggleSetting(
                title: "以桌面窗口兼容模式启动 Steam",
                subtitle: "提高部分 PC 启动器与弹窗游戏的兼容性。",
                isOn: $dockDesktop
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            toggleSetting(
                title: "优先复用已保存的登录令牌",
                subtitle: "离线或弱网环境下可直接免重新登录启动已下载游戏。",
                isOn: $savedSignIn
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            toggleSetting(
                title: "始终离线启动游戏",
                subtitle: "强制以离线模式启动，跳过每次启动时的在线检查。",
                isOn: $alwaysOffline
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            toggleSetting(
                title: "新下载游戏优先存至外接硬盘",
                subtitle: "连接 USB-C 固态硬盘时优先把大型 Steam 游戏下载到外置存储。",
                isOn: $newToSSD
            )
        }
    }

    private var audioSettingsCard: some View {
        settingsCard(title: "音频与混音设置", symbol: "speaker.wave.2.fill", tint: DeckPadTheme.amber) {
            toggleSetting(
                title: "允许其他 App 背景音同时播放",
                subtitle: "开启后游玩游戏时不会打断音乐、播客或画中画视频声音（下次启动游戏生效）。",
                isOn: $mixAudio
            )
            Divider().overlay(DeckPadTheme.strokeSubtle)
            VStack(alignment: .leading, spacing: 10) {
                Text("音频缓冲延迟")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("如游戏中声音爆音/卡顿可适当调大，默认 80 ms 兼顾流畅与低延迟。")
                    .font(.system(size: 12))
                    .foregroundStyle(DeckPadTheme.textSecondary)
                HStack(spacing: 8) {
                    ForEach(audioBufferOptions, id: \.0) { value, label in
                        let selected = audioCushion == value
                        Button { audioCushion = value } label: {
                            Text(label)
                                .font(.system(size: 12, weight: selected ? .bold : .medium))
                                .foregroundStyle(selected ? .black : DeckPadTheme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(selected ? DeckPadTheme.amber : Color.white.opacity(0.08), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var advancedFooterCard: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("底层引擎高级选项与诊断工具")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Text("如需调整 DXMT 渲染参数、手柄按键映射测试、外接存储管理或查看底层英文原版高级开关，可在此打开。")
                    .font(.system(size: 12))
                    .foregroundStyle(DeckPadTheme.textSecondary)
            }
            Spacer()
            Button { showAdvancedEnglish = true } label: {
                Label("打开高级底层设置", systemImage: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(DeckPadTheme.cardElevated, in: Capsule())
                    .overlay(Capsule().strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
    }

    // MARK: - Reusable Building Blocks

    private func settingsCard<Content: View>(title: String, symbol: String, tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
            }
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
    }

    private func toggleSetting(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(DeckPadTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(DeckPadTheme.cyan)
    }

    private func statusTile(title: String, value: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DeckPadTheme.textSecondary)
                Text(value)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
    }

    private func quickChip(_ title: String, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(tint.opacity(0.15), in: Capsule())
                .overlay(Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 1).allowsHitTesting(false))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
