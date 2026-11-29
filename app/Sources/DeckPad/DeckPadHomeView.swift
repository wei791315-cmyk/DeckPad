// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — 13-inch iPad Pro Big-Picture-Inspired Home & Library View
import SwiftUI

struct DeckPadHomeView: View {
    let metrics: DeckPadMetrics
    let onOpenSteam: () -> Void
    let onOpenSystem: () -> Void
    let onOpenSetup: () -> Void
    let onAddLocal: () -> Void

    @EnvironmentObject var model: AppModel
    @EnvironmentObject var session: SessionController
    @Environment(AppRouter.self) private var router

    @ObservedObject private var steam = SteamStore.shared
    @ObservedObject private var drive = ExternalLibrary.shared
    @ObservedObject private var controllers = SteamControllers.shared
    @State private var vcRuntime = VCRuntimeInstaller.shared
    @State private var sharedRuntime = DeckPadSharedRuntimeInstaller.shared

    @State private var selectedID: UUID?
    @State private var searchText = ""
    @State private var filter: LibraryFilter = .all
    @AppStorage("deckpad.hideWelcomeBanner") private var hideWelcomeBanner = false
    @State private var steamClientInstalled = MadeiraDock.clientInstalled
    @State private var steamClientBusy = false
    @State private var steamClientStatus: String?

    enum LibraryFilter: String, CaseIterable, Identifiable {
        case all = "全部游戏"
        case steam = "Steam 游戏"
        case local = "本地导入"
        var id: String { rawValue }
    }

    private var sortedGames: [Game] {
        model.games.enumerated()
            .filter { !drive.isAway($0.element) }
            .sorted {
                let a = $0.element.lastPlayed ?? .distantPast
                let b = $1.element.lastPlayed ?? .distantPast
                return a != b ? a > b : $0.offset < $1.offset
            }
            .map(\.element)
    }

    private var filteredGames: [Game] {
        sortedGames.filter { game in
            switch filter {
            case .all: break
            case .steam: if game.steamAppID == nil && game.dockAppID == nil { return false }
            case .local: if game.steamAppID != nil || game.dockAppID != nil { return false }
            }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return true }
            return game.name.localizedCaseInsensitiveContains(q)
        }
    }

    private var spotlightGame: Game? {
        if let selectedID, let found = filteredGames.first(where: { $0.id == selectedID }) { return found }
        return filteredGames.first ?? sortedGames.first
    }

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.homePath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    statusNoticesRibbon

                    if let featured = spotlightGame {
                        heroSpotlightCard(featured)
                        libraryControlsRow
                        libraryGridSection
                    } else {
                        emptyOnboardingHero
                    }
                }
                .padding(.horizontal, metrics.horizontalPadding)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .background(Color.clear)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                GamePage(gameID: id)
            }
            .containerBackground(for: .navigation) { Color.clear }
        }
        .onAppear {
            session.refreshJIT()
            steamClientInstalled = MadeiraDock.clientInstalled
            sharedRuntime.refresh()
            if selectedID == nil { selectedID = sortedGames.first?.id }
        }
        .task(id: model.games.map(\.id)) {
            await controllers.refresh(ids: model.games.compactMap { $0.steamAppID ?? $0.dockAppID })
        }
    }

    // MARK: - Runtime & Readiness Notices

    @ViewBuilder
    private var statusNoticesRibbon: some View {
        VStack(spacing: 10) {
            if let wait = session.jitWaitMessage, !session.launchOverlayActive {
                noticeBanner(
                    icon: "hourglass",
                    tint: DeckPadTheme.cyan,
                    title: "正在等待激活 JIT",
                    detail: wait,
                    actionTitle: "取消",
                    action: { session.dismiss() }
                )
            }

            if case .failed(let msg) = session.state, !session.launchOverlayActive {
                noticeBanner(
                    icon: "exclamationmark.triangle.fill",
                    tint: DeckPadTheme.crimson,
                    title: "游戏启动失败",
                    detail: msg,
                    actionTitle: "知道了",
                    action: { session.dismiss() }
                )
            }

            if session.restartNeeded && !session.isActive && session.state != .running {
                noticeBanner(
                    icon: "arrow.clockwise.circle.fill",
                    tint: DeckPadTheme.amber,
                    title: "切换下一款游戏前需重启 DeckPad",
                    detail: "由于 iPadOS 单进程限制，退出当前游戏后请上滑关闭并重新打开 DeckPad 再启动另一款游戏，存档与设置均会保留。",
                    actionTitle: nil,
                    action: nil
                )
            }

            if !vcRuntime.available || vcRuntime.busy {
                vcRuntimeNoticeCard
            }

            if !steamClientInstalled || steamClientBusy {
                steamClientNoticeCard
            }

            if steam.signedIn && (!sharedRuntime.installed || sharedRuntime.busy) {
                sharedRuntimeNoticeCard
            }
        }
    }

    private var sharedRuntimeNoticeCard: some View {
        let phase = sharedRuntime.phase
        var tint: Color = DeckPadTheme.indigo
        var title = "建议预装 Steamworks 公共运行库（App 228980）"
        var detail = "请趁现在开着 Steam 加速器提前一键装好；切换 LocalDevVPN 启动游戏时不会因拉取公共运行库超时而卡蓝/黑屏。"
        var progress: Double? = nil
        switch phase {
        case .downloading(let fraction, let text):
            title = text
            detail = "正在通过 Steam 内容服务器下载 Steamworks Common Redistributables..."
            progress = fraction > 0 ? fraction : nil
        case .failed(let msg):
            tint = DeckPadTheme.crimson
            title = "Steamworks 公共运行库下载未完成"
            detail = msg
        case .idle:
            break
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: "shippingbox.and.arrow.backward.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(DeckPadTheme.textPrimary)
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(DeckPadTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                if sharedRuntime.busy {
                    ProgressView().tint(tint).padding(.horizontal, 12)
                } else {
                    Button {
                        Task { await DeckPadSharedRuntimeInstaller.shared.install() }
                    } label: {
                        Text(tint == DeckPadTheme.crimson ? "重试下载" : "一键预装")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(tint, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            if let progress {
                ProgressView(value: progress).tint(tint)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(tint.opacity(0.38), lineWidth: 1).allowsHitTesting(false))
    }

    private var steamClientNoticeCard: some View {
        let tint: Color = (steamClientStatus != nil && !steamClientBusy) ? DeckPadTheme.crimson : DeckPadTheme.cyan
        let title = steamClientBusy
            ? "正在下载 Steam 客户端运行组件..."
            : (steamClientStatus != nil ? "Steam 客户端组件下载未完成" : "需要下载 Steam 客户端运行组件（约 73 MB）")
        let detail = steamClientBusy
            ? (steamClientStatus ?? "正在从 Valve 官方服务器拉取并校验文件...")
            : (steamClientStatus ?? "通过 Steam 启动游戏必须先下载官方客户端组件（约 73 MB）；点击右侧一键下载，下完即可正常启动游戏。")

        return HStack(spacing: 14) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(DeckPadTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(DeckPadTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            if steamClientBusy {
                ProgressView().tint(tint).padding(.horizontal, 12)
            } else {
                Button {
                    downloadSteamClient()
                } label: {
                    Text(steamClientStatus != nil ? "重试下载" : "一键下载")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(tint, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(tint.opacity(0.38), lineWidth: 1).allowsHitTesting(false))
    }

    private func downloadSteamClient() {
        guard !steamClientBusy else { return }
        steamClientBusy = true
        steamClientStatus = "正在连接 Valve 服务器..."
        Task {
            do {
                try await SteamRuntimeInstaller.shared.prepare(prefix: AppModel.prefix) { text in
                    Task { @MainActor in steamClientStatus = text }
                }
                steamClientInstalled = MadeiraDock.clientInstalled
                steamClientStatus = steamClientInstalled ? nil : "下载完成但未检测到客户端文件，请重试。"
            } catch {
                steamClientStatus = "失败原因：\(ErrorText.plain(error))"
            }
            steamClientBusy = false
        }
    }

    private var vcRuntimeNoticeCard: some View {
        let state = vcRuntime.state
        var title = "建议安装微软 Visual C++ 运行库（约 25 MB）"
        var detail = "大量 Steam 游戏依赖官方 VC++ 运行库才能正常启动，点击右侧直接从微软官方下载并校验。"
        var progress: Double? = nil
        var failed = false
        switch state {
        case .downloading(let fraction):
            title = "正在下载微软 Visual C++ 运行库（\(Int((fraction * 100).rounded()))%）"
            detail = "正在从微软官方服务器下载 VC_redist.x64.exe 并校验 SHA-256，请保持网络畅通..."
            progress = fraction
        case .unpacking:
            title = "正在校验并解压微软 Visual C++ 运行库..."
            detail = "正在提取并校验 12 个官方运行库 DLL，即将完成。"
        case .failed(let message):
            title = "微软 Visual C++ 运行库下载失败"
            detail = "失败原因：\(message)（请检查网络或开启代理后点击右侧重试）"
            failed = true
        case .idle:
            break
        }
        let tint: Color = failed ? DeckPadTheme.crimson : DeckPadTheme.amber

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: failed ? "exclamationmark.triangle.fill" : "shippingbox.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(DeckPadTheme.textPrimary)
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(DeckPadTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 12)

                if vcRuntime.busy {
                    ProgressView()
                        .tint(tint)
                        .padding(.horizontal, 12)
                } else {
                    Button {
                        Task { await VCRuntimeInstaller.shared.install() }
                    } label: {
                        Text(failed ? "重试下载" : "一键下载")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(tint, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if let progress {
                ProgressView(value: progress)
                    .tint(tint)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(tint.opacity(0.38), lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    private func noticeBanner(
        icon: String,
        tint: Color,
        title: String,
        detail: String,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(DeckPadTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(DeckPadTheme.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 12)

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(tint, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(tint.opacity(0.38), lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    // MARK: - Big-Picture Hero Spotlight (13-inch iPad Pro OLED)

    private func heroSpotlightCard(_ game: Game) -> some View {
        let isSteamGame = game.dockAppID != nil || game.steamAppID != nil
        let isLaunching = session.isActive && session.game?.id == game.id

        return ZStack(alignment: .bottomLeading) {
            DeckPadArtworkView(gameID: game.id, kind: .hero, fallbackTitle: game.name)
                .frame(maxWidth: .infinity)
                .frame(height: metrics.heroHeight)

            // Cinematic console dark vignette for crystal-clear typography
            LinearGradient(
                colors: [
                    Color.black.opacity(0.10),
                    Color.black.opacity(0.35),
                    Color(red: 0.03, green: 0.05, blue: 0.09).opacity(0.95)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.05, blue: 0.09).opacity(0.88),
                    Color.clear
                ],
                startPoint: .leading,
                endPoint: .center
            )

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    badgePill(
                        text: isSteamGame ? (game.launchDirect == true ? "Steam · 直启模式" : "Steam 本地运行") : "本地 Windows 游戏",
                        symbol: isSteamGame ? "cloud.fill" : "desktopcomputer",
                        tint: DeckPadTheme.cyan
                    )
                    if let level = controllers.level(for: game.steamAppID ?? game.dockAppID) {
                        badgePill(text: level == .full ? "完整手柄支持" : "部分手柄支持", symbol: "gamecontroller.fill", tint: DeckPadTheme.emerald)
                    }
                    badgePill(text: "DXMT / Metal", symbol: "bolt.fill", tint: DeckPadTheme.indigo)
                }

                Text(game.name)
                    .font(.system(size: metrics.isIPadPro13Landscape ? 42 : 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                HStack(spacing: 16) {
                    Label(DeckPadFormat.lastPlayed(game.lastPlayed), systemImage: "clock")
                    Label(DeckPadFormat.playtime(game.playSeconds), systemImage: "timer")
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(DeckPadTheme.textSecondary)

                HStack(spacing: 14) {
                    Button {
                        session.start(game)
                    } label: {
                        HStack(spacing: 10) {
                            if isLaunching {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 16, weight: .bold))
                            }
                            Text(isLaunching ? "正在启动引擎..." : "立即启动")
                                .font(.system(size: 16, weight: .bold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(DeckPadTheme.accentGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: DeckPadTheme.cyan.opacity(0.35), radius: 14, y: 6)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLaunching)

                    Button {
                        router.homePath.append(game.id)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "slider.horizontal.3")
                            Text("游戏设置与云存档")
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 14)
                        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 1).allowsHitTesting(false))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .padding(metrics.isIPadPro13Landscape ? 34 : 22)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1)
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(0.45), radius: 22, y: 12)
    }

    private func badgePill(text: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text(text).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tint.opacity(0.16), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 1).allowsHitTesting(false))
    }

    // MARK: - Search & Filter Controls

    private var libraryControlsRow: some View {
        HStack(spacing: 14) {
            Text("我的游戏库 (\(filteredGames.count))")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            HStack(spacing: 6) {
                ForEach(LibraryFilter.allCases) { item in
                    let active = filter == item
                    Button { filter = item } label: {
                        Text(item.rawValue)
                            .font(.system(size: 13, weight: active ? .bold : .medium))
                            .foregroundStyle(active ? .black : DeckPadTheme.textSecondary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(active ? DeckPadTheme.cyan : Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(DeckPadTheme.textMuted)
                TextField("搜索已安装游戏...", text: $searchText)
                    .textFieldStyle(.plain)
                    .foregroundStyle(.white)
                    .frame(width: metrics.isCompact ? 130 : 220)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(DeckPadTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(DeckPadTheme.cardSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
        }
    }

    // MARK: - Adaptive 4-Column iPad Pro 13" Game Shelf

    private var libraryGridSection: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: metrics.gridSpacing),
            count: metrics.gridColumns
        )
        return LazyVGrid(columns: columns, spacing: metrics.gridSpacing) {
            ForEach(filteredGames) { game in
                gameTile(game)
            }
        }
    }

    private func gameTile(_ game: Game) -> some View {
        let focused = spotlightGame?.id == game.id
        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                DeckPadArtworkView(gameID: game.id, kind: .header, fallbackTitle: game.name)
                    .aspectRatio(460.0 / 215.0, contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .clipped()

                if focused {
                    HStack(spacing: 6) {
                        Button { session.start(game) } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.black)
                                .padding(8)
                                .background(DeckPadTheme.cyan, in: Circle())
                        }
                        .buttonStyle(.plain)

                        Button { router.homePath.append(game.id) } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(8)
                                .background(Color.black.opacity(0.65), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(10)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(game.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(DeckPadFormat.playtime(game.playSeconds))
                        .font(.system(size: 12))
                        .foregroundStyle(DeckPadTheme.textSecondary)
                        .lineLimit(1)
                    Spacer()
                    if game.dockAppID != nil || game.steamAppID != nil {
                        Text("Steam")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(DeckPadTheme.cyan)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(DeckPadTheme.cyan.opacity(0.16), in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(DeckPadTheme.cardSurface)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(focused ? DeckPadTheme.strokeFocus : DeckPadTheme.strokeSubtle, lineWidth: focused ? 2.2 : 1)
                .allowsHitTesting(false)
        )
        .shadow(color: focused ? DeckPadTheme.cyan.opacity(0.28) : .black.opacity(0.25), radius: focused ? 14 : 8, y: 6)
        .scaleEffect(focused ? 1.015 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: focused)
        .contentShape(Rectangle())
        .onTapGesture {
            if selectedID == game.id {
                router.homePath.append(game.id)
            } else {
                selectedID = game.id
            }
        }
        .contextMenu {
            Button { session.start(game) } label: { Label("立即启动", systemImage: "play.fill") }
            Button { router.homePath.append(game.id) } label: { Label("游戏详情与设置", systemImage: "slider.horizontal.3") }
        }
    }

    // MARK: - First-Launch Empty Console Stage

    private var emptyOnboardingHero: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !hideWelcomeBanner {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("欢迎使用 DeckPad")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("登录 Steam 同步你的游戏库或导入本地游戏，即可在 iPad 本地运行 Windows 游戏，支持手柄、键鼠与触控。")
                            .font(.system(size: 13))
                            .foregroundStyle(DeckPadTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { hideWelcomeBanner = true }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(DeckPadTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .background(Color.white.opacity(0.08), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭欢迎横幅")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DeckPadTheme.cardElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
            }

            let cols = Array(repeating: GridItem(.flexible(), spacing: 18), count: metrics.isCompact ? 1 : 3)
            LazyVGrid(columns: cols, spacing: 18) {
                actionCard(
                    symbol: "qrcode",
                    tint: DeckPadTheme.cyan,
                    title: "1. 登录 Steam 同步库",
                    subtitle: "扫码或账号登录你的 Steam，直接将已购游戏下载到 iPad 本地。",
                    cta: "前往 Steam 库",
                    action: onOpenSteam
                )
                actionCard(
                    symbol: "bolt.shield.fill",
                    tint: DeckPadTheme.emerald,
                    title: "2. 激活 JIT 与运行库",
                    subtitle: "完成一次性配对与微软 VC++ 运行库安装，释放全速转译性能。",
                    cta: "打开系统设置",
                    action: onOpenSystem
                )
                actionCard(
                    symbol: "folder.badge.plus",
                    tint: DeckPadTheme.indigo,
                    title: "3. 导入本地游戏",
                    subtitle: "也可从「文件」App 直接导入已有 Windows 游戏目录或 .exe 安装包。",
                    cta: "添加本地游戏",
                    action: onAddLocal
                )
            }
        }
    }

    private func actionCard(symbol: String, tint: Color, title: String, subtitle: String, cta: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(DeckPadTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(action: action) {
                HStack {
                    Text(cta).font(.system(size: 14, weight: .bold))
                    Spacer()
                    Image(systemName: "arrow.right")
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(tint.opacity(0.24), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.45), lineWidth: 1).allowsHitTesting(false))
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
    }
}
