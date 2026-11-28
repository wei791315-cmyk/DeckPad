// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — Standalone iPad Pro Steam Local Gaming Shell
import SwiftUI

enum DeckPadTab: String, CaseIterable, Identifiable {
    case home
    case steam
    case store
    case downloads
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "首页"
        case .steam: return "Steam 库"
        case .store: return "Steam 商店"
        case .downloads: return "下载"
        case .system: return "系统与引擎"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "sparkles.rectangle.stack.fill"
        case .steam: return "cloud.fill"
        case .store: return "bag.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .system: return "cpu.fill"
        }
    }
}

/// Top-level DeckPad shell designed for 13-inch iPad Pro (M5) with a Big-Picture-inspired console header
/// and complete wiring to the Madeira/Wine/FEX/DXMT runtime and native Steam client.
struct DeckPadRootView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var session: SessionController
    @Environment(UpdateService.self) private var updates
    @Environment(\.scenePhase) private var scenePhase

    @State private var router = AppRouter()
    @State private var activeTab: DeckPadTab = .home
    @State private var scope = FocusScope()
    @State private var installerError: String?
    @State private var showPairSheet = false
    @State private var showImportPairing = false
    @State private var pairingAlert: String?
    @State private var confirmHeaderSignOut = false

    @ObservedObject private var steam = SteamStore.shared
    @ObservedObject private var drives = DriveWatcher.shared

    private var isFailed: Bool {
        if case .failed = session.state { return true }
        return false
    }

    private var activeDownloadCount: Int {
        Downloads.items().filter { [.running, .queued, .stopped, .ready].contains($0.kind) }.count
    }

    var body: some View {
        @Bindable var router = router
        GeometryReader { geo in
            let metrics = DeckPadMetrics(size: geo.size)
            ZStack {
                DeckPadTheme.canvasGradient.ignoresSafeArea()

                VStack(spacing: 0) {
                    consoleHeaderBar(metrics: metrics)
                    Divider().overlay(DeckPadTheme.strokeSubtle)

                    Group {
                        switch activeTab {
                        case .home:
                            DeckPadHomeView(
                                metrics: metrics,
                                onOpenSteam: { activeTab = .steam },
                                onOpenSystem: { activeTab = .system },
                                onOpenSetup: { router.showSetup = true },
                                onAddLocal: { router.showAdd = true }
                            )
                        case .steam:
                            DeckPadSteamView(
                                metrics: metrics,
                                onOpenDownloads: { activeTab = .downloads },
                                onOpenStore: { activeTab = .store }
                            )
                        case .store:
                            DeckPadStoreView(metrics: metrics, onSyncAndOpenLibrary: { activeTab = .steam })
                        case .downloads:
                            DeckPadDownloadsView(metrics: metrics)
                        case .system:
                            DeckPadSystemView(
                                metrics: metrics,
                                onOpenSetup: { router.showSetup = true },
                                onPairDevice: { showPairSheet = true },
                                onImportPairing: { showImportPairing = true }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(DeckPadTheme.cyan)
        .environment(router)
        .environment(\.artLoader, AppArt.loader)
        .navScope(scope)
        .edgeSwipeBack()
        .onAppear {
            scope.onSection = { step in
                let tabs = DeckPadTab.allCases
                let idx = tabs.firstIndex(of: activeTab) ?? 0
                activeTab = tabs[(idx + step + tabs.count) % tabs.count]
                scope.focused = nil
            }
            scope.onBack = {
                if !router.homePath.isEmpty { router.homePath.removeLast() }
            }
        }
        .onChange(of: router.tab) { _, newTab in
            switch newTab {
            case .library: activeTab = .home
            case .stores:
                if router.storesSelection == .downloads { activeTab = .downloads }
                else { activeTab = .steam }
            case .settings, .compatibility, .social:
                activeTab = .system
            }
        }
        .onReceive(session.objectWillChange) { _ in
            DispatchQueue.main.async { LaunchOverlay.shared.update(session: session) }
        }
        .overlay { UpdateProgressOverlay() }
        .sheet(isPresented: $router.showAdd) {
            AddGameFlow(
                onSteam: { router.showAdd = false; activeTab = .steam },
                onEpic: { router.showAdd = false; activeTab = .steam },
                onGog: { router.showAdd = false; activeTab = .steam },
                onItch: { router.showAdd = false; activeTab = .steam },
                onAmazon: { router.showAdd = false; activeTab = .steam },
                onEA: { router.showAdd = false; activeTab = .steam },
                onInstaller: { router.pickInstaller = true }
            )
            .environmentObject(model)
            .environment(router)
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $router.pickInstaller) {
            FilePickerSheet(
                onPick: { urls in
                    router.pickInstaller = false
                    do {
                        session.start(try model.installerGame(from: urls[0]))
                    } catch {
                        installerError = ErrorText.plain(error)
                    }
                },
                onCancel: { router.pickInstaller = false }
            )
        }
        .sheet(isPresented: $showPairSheet) {
            PairOnDeviceView().preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showImportPairing) {
            FilePickerSheet(
                onPick: { urls in
                    showImportPairing = false
                    do {
                        try BuiltinJIT.importPairing(from: urls[0])
                        pairingAlert = "配对文件导入成功，可以激活本地 JIT。"
                    } catch {
                        pairingAlert = "配对文件无效：\(ErrorText.plain(error))"
                    }
                },
                onCancel: { showImportPairing = false }
            )
        }
        .alert("无法启动安装程序", isPresented: Binding(get: { installerError != nil }, set: { if !$0 { installerError = nil } })) {
            Button("确定", role: .cancel) { installerError = nil }
        } message: {
            Text(installerError ?? "")
        }
        .alert("配对文件", isPresented: Binding(get: { pairingAlert != nil }, set: { if !$0 { pairingAlert = nil } })) {
            Button("确定", role: .cancel) { pairingAlert = nil }
        } message: {
            Text(pairingAlert ?? "")
        }
        .alert("退出 Steam 账号？", isPresented: $confirmHeaderSignOut) {
            Button("取消", role: .cancel) {}
            Button("退出登录", role: .destructive) { steam.signOut() }
        } message: {
            Text("已下载到 iPad 本地的游戏文件和存档会保留，你可以随时切换或重新登录。")
        }
        .fullScreenCover(isPresented: $router.showSetup) {
            SetupGuideView(
                openAdd: { router.showAdd = true },
                openSteam: { router.showSetup = false; activeTab = .steam },
                openEpic: { router.showSetup = false; activeTab = .steam },
                openGog: { router.showSetup = false; activeTab = .steam },
                openItch: { router.showSetup = false; activeTab = .steam },
                openAmazon: { router.showSetup = false; activeTab = .steam },
                openEA: { router.showSetup = false; activeTab = .steam }
            )
            .environmentObject(model)
            .environment(updates)
            .preferredColorScheme(.dark)
        }
        .fullScreenCover(isPresented: Binding(
            get: { session.state != .idle && session.state != .enablingJIT && !isFailed },
            set: { if !$0 { session.dismiss() } }
        )) {
            SessionView().environmentObject(session)
        }
        .onChange(of: session.isActive) { _, running in
            SteamStore.shared.gameRunning(running)
            AutoLandscape.apply(landscape: running && AutoLandscape.wanted(for: session.game))
            if !running, !session.failureOnScreen {
                VPNGuard.shared.restoreIfPaused()
                CellularGuard.shared.restoreIfPaused()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                VPNGuard.shared.recheck()
                CellularGuard.shared.recheck()
                SteamStore.shared.refreshIfStale()
                session.refreshJIT()
                Task { await AutoFixRules.shared.refreshIfStale() }
                Task { await CompatStore.shared.flushQueue(); await CompatStore.shared.refreshBadges(for: model.games) }
                Task { await DriveWatcher.shared.foreground() }
            }
            DriveWatcher.shared.setActive(phase == .active)
        }
        .confirm(
            "检测到外接硬盘",
            message: drives.offer.map { "是否扫描「\($0.name)」中的 Steam 游戏并加入 DeckPad 游戏库？" },
            confirmTitle: "扫描",
            isPresented: Binding(get: { drives.offer != nil }, set: { if !$0 { drives.decline() } })
        ) {
            drives.accept()
        }
        .confirm(
            drives.report?.title ?? "",
            message: drives.report?.message,
            confirmTitle: "好",
            isPresented: Binding(get: { drives.report != nil }, set: { if !$0 { drives.report = nil } })
        ) {
            drives.report = nil
        }
        .task {
            await Task.detached(priority: .utility) {
                SteamClientTraces.scrub()
                SecretFiles.sweep()
            }.value
            StoreNetwork.purgeOldCache()
        }
        .task {
            CrashEvidence.captureIfNeeded()
            AutoFixRules.shared.start()
            AutoFixStore.shared.evaluateAfterLaunch()
            _ = NetworkStatus.shared
            CellularGuard.warmUp()
            BackgroundRun.shared.start()
            ControllerInput.shared.start()
            SteamStore.shared.onInstalled = { [weak model] game, exe in
                guard let model else { return }
                if let exe {
                    model.add(exe: exe, name: game.name, steamAppID: game.id, dockAppID: game.id)
                } else {
                    SteamStore.shared.error = "\(game.name) 已下载完成，但未自动定位启动程序，请点击右上角「+」手动选择 .exe。"
                }
            }
            SteamStore.shared.start()
            DriveWatcher.shared.model = model
            DriveWatcher.shared.setActive(true)
            Task { await DriveWatcher.shared.foreground() }
            let info = Bundle.main.infoDictionary
            LogStore.shared.log("[deckpad] DeckPad \(info?["CFBundleShortVersionString"] as? String ?? "1.0.0") (\(info?["CFBundleVersion"] as? String ?? "1")), engine \(CompatEngine.id), \(Bundle.main.bundleIdentifier ?? "com.deckpad.ipad")")
            DockOffline.begin()
            InstallCheck.logReport()
            if !session.isActive { await TunnelManager.shared.stopLeftoverTunnel() }
            VPNGuard.shared.restoreIfPaused()
            CellularGuard.shared.restoreIfPaused()
        }
    }

    // MARK: - Big-Picture-Inspired iPad Pro Console Bar

    private func consoleHeaderBar(metrics: DeckPadMetrics) -> some View {
        HStack(spacing: metrics.isCompact ? 10 : 18) {
            brandMark(metrics: metrics)
            Spacer(minLength: 8)
            navigationPills(metrics: metrics)
            Spacer(minLength: 8)
            statusPills(metrics: metrics)
        }
        .padding(.horizontal, metrics.horizontalPadding)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.28))
    }

    private func brandMark(metrics: DeckPadMetrics) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(DeckPadTheme.accentGradient)
                    .frame(width: 34, height: 34)
                Image(systemName: "diamond.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
            }
            if !metrics.isCompact {
                VStack(alignment: .leading, spacing: 1) {
                    Text("DeckPad")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(DeckPadTheme.textPrimary)
                }
            }
        }
    }

    private func navigationPills(metrics: DeckPadMetrics) -> some View {
        HStack(spacing: metrics.isCompact ? 4 : 8) {
            ForEach(DeckPadTab.allCases) { tab in
                navigationPill(tab: tab, metrics: metrics)
            }
        }
        .padding(4)
        .background(Color.black.opacity(0.32), in: Capsule())
        .overlay(Capsule().strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
    }

    private func navigationPill(tab: DeckPadTab, metrics: DeckPadMetrics) -> some View {
        let selected = activeTab == tab
        let badgeCount = (tab == .downloads) ? activeDownloadCount : 0
        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                activeTab = tab
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 14, weight: .semibold))
                if !metrics.isCompact || selected {
                    Text(tab.title)
                        .font(.system(size: 14, weight: selected ? .bold : .medium))
                }
                if badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(DeckPadTheme.cyan, in: Capsule())
                }
            }
            .foregroundStyle(selected ? .white : DeckPadTheme.textSecondary)
            .padding(.horizontal, metrics.isCompact ? 12 : 16)
            .padding(.vertical, 9)
            .background {
                if selected {
                    Capsule().fill(DeckPadTheme.accentGradient)
                } else {
                    Capsule().fill(Color.white.opacity(0.06))
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func statusPills(metrics: DeckPadMetrics) -> some View {
        let hasPairing = BuiltinJIT.hasPairing
        let jitColor: Color = session.jitEnabled ? DeckPadTheme.emerald : (hasPairing ? DeckPadTheme.amber : DeckPadTheme.crimson)
        let jitLabel: String = session.jitEnabled ? "JIT 已激活" : (hasPairing ? "JIT 已配对" : "JIT 未配对")
        let steamIcon: String = steam.signedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle"
        let steamColor: Color = steam.signedIn ? DeckPadTheme.cyan : DeckPadTheme.textSecondary
        let steamLabel: String = steam.signedIn ? (steam.accountName ?? "Steam 账号") : "登录 Steam"

        return HStack(spacing: 10) {
            if !metrics.isCompact {
                Menu {
                    Text(session.jitEnabled
                         ? "JIT 加速已激活，可直接运行游戏"
                         : (hasPairing ? "已完成设备配对，启动游戏时会自动挂载 JIT" : "尚未配对本机 JIT，运行大型 PC 游戏前需完成一次配对"))
                    Divider()
                    Button { showPairSheet = true } label: {
                        Label("本机配对 (iPadOS 27+)", systemImage: "link.badge.plus")
                    }
                    Button { showImportPairing = true } label: {
                        Label("导入配对文件", systemImage: "doc.badge.plus")
                    }
                    Button { activeTab = .system } label: {
                        Label("打开 JIT 与 LocalDevVPN 设置", systemImage: "slider.horizontal.3")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(jitColor)
                            .frame(width: 8, height: 8)
                        Text(jitLabel)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DeckPadTheme.textPrimary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(DeckPadTheme.textMuted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(DeckPadTheme.cardSurface, in: Capsule())
                    .overlay(Capsule().strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                    .contentShape(Capsule())
                }
            }

            if ControllerInput.shared.connected {
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DeckPadTheme.emerald)
                    .padding(8)
                    .background(DeckPadTheme.emerald.opacity(0.16), in: Circle())
            }

            if metrics.isTabletWide {
                if steam.signedIn {
                    Menu {
                        Text("已登录：\(steamLabel)（\(steam.owned.count) 款游戏）")
                        Divider()
                        Button {
                            Task { await steam.refresh(interactive: true) }
                        } label: {
                            Label("刷新 Steam 游戏库", systemImage: "arrow.clockwise")
                        }
                        Button { activeTab = .store } label: {
                            Label("浏览 Steam 商店", systemImage: "bag.fill")
                        }
                        Button { activeTab = .system } label: {
                            Label("账户与云存档设置", systemImage: "gearshape.fill")
                        }
                        Divider()
                        Button(role: .destructive) {
                            confirmHeaderSignOut = true
                        } label: {
                            Label("退出登录 / 切换账号", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: steamIcon)
                                .foregroundStyle(steamColor)
                            Text(steamLabel)
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(DeckPadTheme.textMuted)
                        }
                        .foregroundStyle(DeckPadTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(DeckPadTheme.cardSurface, in: Capsule())
                        .overlay(Capsule().strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                        .contentShape(Capsule())
                    }
                } else {
                    Button { activeTab = .steam } label: {
                        HStack(spacing: 6) {
                            Image(systemName: steamIcon)
                                .foregroundStyle(steamColor)
                            Text(steamLabel)
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(DeckPadTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(DeckPadTheme.cardSurface, in: Capsule())
                        .overlay(Capsule().strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Button { router.showAdd = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(DeckPadTheme.cardElevated, in: Circle())
                    .overlay(Circle().strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加游戏")
        }
    }
}
