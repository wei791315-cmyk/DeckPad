// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 The Porthole authors. See LICENSE.
import SwiftUI

/// One game: its art, Play, the three settings most people touch, and four doors to the rest. Each door opens a page of its own, so this page stays short.
struct GamePage: View {
    let gameID: UUID
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var session: SessionController
    @Environment(AppRouter.self) private var router
    @ObservedObject private var steam = SteamStore.shared
    @ObservedObject private var friendsStore = SteamFriendsStore.shared
    @ObservedObject private var workshopStore = SteamWorkshopStore.shared
    @ObservedObject private var infoStore = SteamInfoStore.shared
    @ObservedObject private var progress = SteamAchievementProgress.shared
    @ObservedObject private var compat = CompatStore.shared
    @Environment(\.focusScope) private var scope
    @Environment(\.verticalSizeClass) private var vSize
    @State private var sub: Sub?
    @State private var subScope = FocusScope()
    @State private var sizeText = "计算中…"
    @State private var bits: Int?
    @State private var confirmDelete = false
    @State private var confirmRemove = false
    @State private var writing = false
    @State private var browseScope = FocusScope()
    @State private var installTick = 0
    @State private var reinstallNote: String?
    @State private var browsing = false
    @State private var argsText = ""
    @State private var changingProgram = false
    @State private var programScope = FocusScope()

    private var game: Game? { model.games.first { $0.id == gameID } }

    var body: some View {
        Group {
            if let game {
                ZStack(alignment: .top) {
                    GeometryReader { geo in
                        let wide = geo.size.width > geo.size.height * 1.05
                        if wide {
                            // Wide (an iPad, a phone held sideways): the game on the left, its settings scrolling on the right.
                            HStack(alignment: .top, spacing: 0) {
                                FocusScroll {
                                    hero(game, back: true).padding(.horizontal, 20).padding(.vertical, vSize == .compact ? 8 : 14)
                                }
                                .frame(width: min(vSize == .compact ? 340 : 400, geo.size.width * 0.42))
                                FocusScroll {
                                    VStack(alignment: .leading, spacing: vSize == .compact ? 12 : 18) { content(game) }
                                        .padding(.horizontal, 20).padding(.vertical, vSize == .compact ? 8 : 14)
                                        .frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
                                }
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 0) {
                                PillButton(id: "gp-back", title: "返回首页", symbol: "chevron.left") { leave() }
                                    .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 6)
                                FocusScroll {
                                    VStack(alignment: .leading, spacing: 18) {
                                        hero(game, back: false)
                                        content(game)
                                    }
                                    .padding(.horizontal, 24).padding(.vertical, 8)
                                    .frame(maxWidth: 820, alignment: .leading).frame(maxWidth: .infinity)
                                }
                            }
                        }
                    }
                }
                // Glass surfaces (buttons, panels, chips, rows) are drawn darker here: this page can sit on a light picture, and white words on pale glass were hard to read.
                .shadedGlass()
                // The picture is Home's own, drawn by the app's frame at the same size and place: going between Home and this page it does not change or reload.
                .background {
                    GeometryReader { geo in
                        BackdropPublisher(game: GameCardData(id: game.id, name: game.name, subtitle: ""), fraction: geo.size.height > geo.size.width ? 0.72 : 0.8, owner: "page", dim: 0.3)
                    }
                }
                .task(id: game.exe) {
                    sizeText = await GameInfo.folderSize(for: game)
                    bits = await Task.detached { AppModel.peBits(windowsPath: game.exe) }.value
                    argsText = game.args
                }
                .task { await compat.ensureFingerprint(for: game) }
                .task(id: steam.signedIn) { if steam.signedIn { await friendsStore.refresh() } }
                .task(id: steam.signedIn) { if steam.signedIn, let id = game.steamAppID ?? game.dockAppID { await progress.refresh(appID: id, store: steam) } }
                .task(id: game.steamAppID ?? game.dockAppID) { if let id = game.steamAppID ?? game.dockAppID { await infoStore.refresh(appID: id) } }
                .task(id: steam.signedIn) {
                    if steam.signedIn, let id = game.steamAppID ?? game.dockAppID { await SteamWorkshopStore.shared.checkForUpdates(appID: id, gameName: game.name, download: SteamWorkshopStore.autoUpdate) }
                }
                .sheet(item: $sub) { s in
                    GameSubSheet(title: s.title, scope: subScope, close: { sub = nil }) { subContent(s, game) }
                        // The program picker is presented FROM this sheet, over it: a sheet put on the page underneath cannot open until the one above it is closed.
                        .sheet(isPresented: $changingProgram) {
                            ChangeProgramSheet(game: game, scope: programScope, close: { changingProgram = false }).environmentObject(model).preferredColorScheme(Theme.scheme)
                        }
                        .environmentObject(model).environmentObject(session).environment(router)
                }
                .sheet(isPresented: $writing) { ReportSheet(game: game).environmentObject(model).preferredColorScheme(Theme.scheme) }
                .sheet(isPresented: $browsing) {
                    CompatGameSheet(gameID: compat.candidateIDs(for: game).first ?? "none", title: game.name, game: game, scope: browseScope) { browsing = false }.environmentObject(model)
                }
                .confirm("删除《\(game.name)》的本地文件？", message: "将释放 iPad 存储空间，后续可随时在 Steam 库重新下载。", confirmTitle: "删除文件", destructive: true, isPresented: $confirmDelete) {
                    if let id = game.dockAppID, let owned = steam.owned.first(where: { $0.id == id }) { steam.uninstall(owned) }
                    model.remove(game); leave()
                }
                .confirm("从游戏库移除《\(game.name)》？", message: "仅从列表移除，本地文件仍会保留在设备上。", confirmTitle: "移除", destructive: true, isPresented: $confirmRemove) {
                    model.remove(game); leave()
                }
            } else {
                VStack(spacing: 14) {
                    Text("该游戏已移除").foregroundStyle(Theme.textDim)
                    PillButton(id: "gp-gone", title: "返回", symbol: "chevron.left") { leave() }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .containerBackground(for: .navigation) { Color.clear }
        .onNavBack { leave(); return true }
        .onAppear { scope?.defaultFocus = "gp-play"; scope?.focused = "gp-play" }
    }

    private func leave() {
        if !router.homePath.isEmpty { router.homePath.removeLast() }
        scope?.focused = gameID          // the tile you came from lights up again
    }

    // MARK: Top

    private func hero(_ g: Game, back: Bool) -> some View {
        let busy = session.isActive
        let preparing = busy && session.game == g
        let steamLaunch = g.dockAppID != nil && g.launchDirect != true
        let relFmt: RelativeDateTimeFormatter = { let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "zh_CN"); return f }()
        let stats = [GameHeroStat(symbol: "clock.fill", title: "最近游玩", value: g.lastPlayed.map { relFmt.localizedString(for: $0, relativeTo: Date()) } ?? "从未游玩"),
                     GameHeroStat(symbol: "hourglass", title: "累计时长", value: GameInfo.duration(g.playSeconds ?? 0)),
                     GameHeroStat(symbol: "internaldrive.fill", title: "本机占用", value: sizeText)]
        return GameHero(id: g.id, name: g.name, stats: stats, playTitle: preparing ? "正在启动" : "开始游戏", playEnabled: !busy, play: { session.start(g) },
                        back: back ? { leave() } : nil, compact: vSize == .compact) { chips(g, steamLaunch: steamLaunch) }
    }

    @ViewBuilder private func chips(_ g: Game, steamLaunch: Bool) -> some View {
        if let store = g.store { StoreChip(store: store) }
        // The store chip says where the game came from; "直启" is for a game run without its launcher.
        if g.store == nil || (g.store == .steam && !steamLaunch) { GlowChip(text: "直启模式", symbol: "play.fill", tint: .white) }
        if let bits { GlowChip(text: "\(bits) 位", tint: .white) }
        if let level = SteamControllers.shared.level(for: g.steamAppID ?? g.dockAppID) { ControllerPillButton(level: level) }
        if let info = infoStore.info(for: g.steamAppID ?? g.dockAppID) {
            if let r = info.reviews {
                GlowChip(text: "\(r.text) \u{00B7} \(r.percent)%", symbol: r.score >= 7 ? "hand.thumbsup.fill" : (r.score >= 5 ? "hand.thumbsup" : "hand.thumbsdown.fill"),
                         tint: r.score >= 7 ? Theme.good : (r.score >= 5 ? Theme.warn : Theme.bad))
            }
            if info.deck != .unknown { GlowChip(text: info.deck.title, symbol: "gamecontroller", tint: info.deck == .verified ? Theme.good : (info.deck == .playable ? Theme.warn : Theme.textDim)) }
        }
        if compat.showBadges, let verdict = compat.badges[g.id]?.verdict { BadgePill(badge: BadgeData(symbol: verdict.symbol, text: verdict.title, tint: verdict.color)) }
        else if compat.showBadges, let past = compat.badges[g.id]?.past { BadgePill(badge: BadgeData(symbol: past.symbol, text: past.text, tint: past.color)) }
        else if compat.showBadges, compat.isUntested(g) { BadgePill(badge: BadgeData(symbol: "questionmark.circle.fill", text: "暂无测试报告", tint: Theme.textDim)) }
    }

    // MARK: Sections

    /// The pages behind the doors on this page.
    enum Sub: String, Identifiable {
        case controls, compat, more, about, achievements, workshop, friends, news, cloud, problem
        var id: String { rawValue }
        var title: String { switch self { case .controls: "操控与按键"; case .compat: "兼容性反馈"; case .more: "更多高级选项"; case .about: "关于与文件"; case .achievements: "Steam 成就"; case .friends: "正在游玩的好友"; case .news: "新闻与更新日志"; case .workshop: "创意工坊"; case .cloud: "Steam 云存档"; case .problem: "反馈运行问题" } }
    }

    @ViewBuilder private func content(_ g: Game) -> some View {
        playSection(g)
        LastRunCard(game: g)
        CopyNoteCard(game: g)
        if steam.signedIn, let appID = g.dockAppID { SteamCloudCard(appID: appID, store: steam) { open(.cloud) } }
        SettingsGroup(title: "操控与进阶") {
            ActionRow(id: "gp-door-controls", symbol: "gamecontroller.fill", title: "手柄与按键映射", subtitle: Self.controlsSummary(g)) { open(.controls) }
            ActionRow(id: "gp-door-more", symbol: "slider.horizontal.3", title: "更多选项", subtitle: "内存 Swap、帧率、引擎参数与启动项") { open(.more) }
        }
        if g.steamAppID ?? g.dockAppID != nil {
            SettingsGroup(title: "Steam 扩展") {
                ActionRow(id: "gp-door-news", symbol: "newspaper.fill", title: "新闻与更新公告", subtitle: "来自 Steam 官方动态") { open(.news) }
                if steam.signedIn {
                    ActionRow(id: "gp-door-achievements", symbol: "trophy.fill", title: "Steam 成就", subtitle: progress.summary(for: g.steamAppID ?? g.dockAppID) ?? "查看你的成就进度") { open(.achievements) }
                    ActionRow(id: "gp-door-friends", symbol: "person.2.fill", title: "正在游玩的好友", subtitle: friendsSubtitle(g.steamAppID ?? g.dockAppID ?? 0)) { open(.friends) }
                    ActionRow(id: "gp-door-workshop", symbol: "puzzlepiece.extension.fill", title: "创意工坊", subtitle: workshopSubtitle(g.steamAppID ?? g.dockAppID ?? 0), badge: "测试版") { open(.workshop) }
                }
            }
        }
        SettingsGroup(title: "兼容性与反馈") {
            ActionRow(id: "gp-door-compat", symbol: "checkmark.seal.fill", title: "其他玩家运行表现", subtitle: compatSummary(g)) { open(.compat) }
            let reported = compat.hasReported(g), untested = compat.badges[g.id]?.verdict == nil
            let earlier = compat.badges[g.id]?.earlier?.reports ?? 0
            ActionRow(id: "gp-door-report", symbol: "square.and.pencil",
                      title: reported ? "更新我的运行反馈" : (untested ? (earlier > 0 ? "提交当前版本运行反馈" : "成为首位提交测试反馈的玩家") : "提交运行表现反馈"),
                      subtitle: reported ? "你已提交过当前版本的反馈。" : (untested ? "当前引擎版本暂无反馈，不到 1 分钟即可提交。" : "分享这款游戏在你的设备上的运行效果"),
                      chevron: false, prominent: untested && !reported) { writing = true }
            ActionRow(id: "gp-door-problem", symbol: "exclamationmark.bubble.fill", title: "反馈异常与查看诊断", subtitle: "打包并发送最近一次异常运行日志") { open(.problem) }
        }
        SettingsGroup(title: "文件管理") {
            ActionRow(id: "gp-door-about", symbol: "info.circle.fill", title: "关于与本地文件", subtitle: sizeText) { open(.about) }
        }
    }

    private func workshopSubtitle(_ appID: Int) -> String {
        let n = workshopStore.updates[appID] ?? 0
        return n > 0 ? "有 \(n) 项模组更新" : "模组与社区创意内容"
    }

    /// "2 位好友正在玩" / "当前暂无好友在玩"
    private func friendsSubtitle(_ appID: Int) -> String {
        guard friendsStore.loaded, friendsStore.error == nil || !friendsStore.friends.isEmpty else { return "查看正在玩这款游戏的 Steam 好友" }
        let names = friendsStore.playing(game: appID).map(\.name)
        switch names.count {
        case 0: return "当前暂无好友在玩"
        case 1: return "\(names[0]) 正在游玩"
        default: return "\(names.count) 位好友正在游玩"
        }
    }

    private func open(_ s: Sub) { subScope.focused = nil; sub = s }

    private func compatSummary(_ g: Game) -> String {
        if let v = compat.badges[g.id]?.verdict { return v.title }
        if let p = compat.badges[g.id]?.past { return p.text }
        return compat.hasReported(g) ? "暂无测试报告" : "暂无测试报告 · 欢迎提交首份反馈"
    }

    @ViewBuilder private func subContent(_ s: Sub, _ g: Game) -> some View {
        switch s {
        case .controls:
            GameControlsCard(gameID: g.id)
            controlsSection(g)
            GameBindsSection(gameID: g.id)
        case .compat: compatSection(g)
        case .more:
            TestedSetupGroup(gameID: g.id)
            RecommendedSettingsGroup(gameID: g.id)
            performanceSection(g)
            GameEngineSection(gameID: g.id)
            launchOptionsGroups(g)
        case .about: detailsSection(g)
        case .problem: ReportProblemPage(game: g.name).environment(\.embeddedPage, true)
        case .achievements: if let id = g.steamAppID ?? g.dockAppID { SteamAchievementsContent(appID: id, store: steam) }
        case .friends: if let id = g.steamAppID ?? g.dockAppID { SteamFriendsList(onlyIn: id) }
        case .news: if let id = g.steamAppID ?? g.dockAppID { SteamNewsList(appID: id) }
        case .workshop: if let id = g.steamAppID ?? g.dockAppID { SteamWorkshopContent(appID: id, name: g.name, store: steam) }
        case .cloud: if let id = g.dockAppID { SteamCloudContent(appID: id, name: g.name, store: steam) }
        }
    }

    /// Asks a question that belongs to this page while a sub page is open: close the sub page first, so the question is not hidden behind it.
    private func ask(_ question: @escaping () -> Void) {
        sub = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { question() }
    }

    private func playSection(_ g: Game) -> some View {
        let s = g.settings ?? GameSettings()
        let aspect = LaunchSettings.screenAspect
        let globalRes = DisplayResolution.resolve(id: LaunchSettings.globalResolution, screenAspect: aspect).text
        return VStack(alignment: .leading, spacing: 18) {
            SettingsGroup(title: "启动设置") {
                if let dockID = g.dockAppID {
                    ChoiceRow(id: "gp-mode", symbol: "shield.checkered", title: "启动方式",
                              info: "通过 Steam：由 Valve 官方客户端核验授权并启动（绝大多数正版 Steam 游戏都需要）。直接运行：跳过 Steam 直接运行主程序，仅适用于无 Steam 强校验的单机游戏，否则可能卡在首屏。",
                              options: [(false, "通过 Steam"), (true, "直接运行")], selection: Binding(get: { g.launchDirect == true }, set: { model.setLaunchDirect($0, for: g) }))
                    if g.launchDirect != true, DockOffline.enabled {
                        OfflineMarkRow(appID: dockID)
                        OverrideRow(id: "gp-signin", symbol: "person.badge.key.fill", title: "Steam 登录方式",
                                    info: "优先已保存登录：联网进过一次游戏后，后续复用离线缓存，更快启动且不怕开 LocalDevVPN 断外网；每次联网登录：每次都连 Steam 服务器；始终离线启动：强制离线登录（需至少联网成功启动过一次）。",
                                    value: s.steamSignIn, globalText: DockOffline.alwaysOfflineWanted ? "始终离线启动" : (DockOffline.savedSignInWanted ? "优先已保存登录" : "每次联网登录"),
                                    options: [(0, "优先已保存登录"), (1, "每次联网登录"), (2, "始终离线启动")]) { v in setting(g) { $0.steamSignIn = v } }
                    }
                }
                OverrideRow(id: "gp-res", symbol: "display", title: "渲染分辨率", info: "游戏内部看到的画面分辨率，默认跟随「系统与引擎」全局设置，下次启动游戏生效。",
                            value: DisplayResolution.offered(s.resolution), globalText: globalRes,
                            options: DisplayResolution.allIDs.map { ($0, DisplayResolution.title(id: $0, screenAspect: aspect)) }) { v in setting(g) { $0.resolution = v } }
                OverrideRow(id: "gp-landscape", symbol: "rectangle.landscape.rotate", title: "屏幕方向",
                            info: "横屏锁定：启动游戏后强制锁定横屏；跟随设备：随 iPad 旋转自由切换。",
                            value: s.autoLandscape, globalText: AutoLandscape.appWide ? "横屏锁定" : "跟随设备",
                            options: [(1, "横屏锁定"), (0, "跟随设备")]) { v in setting(g) { $0.autoLandscape = v } }
                OverrideRow(id: "gp-power", symbol: "bolt.fill", title: "性能模式", info: "性能模式最高解锁 120 FPS（ProMotion），均衡/省电模式稳定 30 FPS 更低发热。",
                            value: s.powerMode, globalText: PowerManager.shared.chosen.title,
                            options: PowerMode.allCases.map { ($0.rawValue, $0.title) }) { v in setting(g) { $0.powerMode = v } }
            }
            if !s.isEmpty {
                ActionRow(id: "gp-reset", symbol: "arrow.counterclockwise", title: "恢复为全局默认设置", chevron: false) { model.update(g) { $0.settings = nil } }
            }
        }
    }

    /// Windows installers a Steam game brings with it: only for Steam games, and rarely needed.
    @ViewBuilder private func installsGroup(_ g: Game) -> some View {
        if let appID = g.dockAppID {
            SettingsGroup(title: "首次运行库安装脚本") {
                        ChoiceRow(id: "gp-installs", symbol: "shippingbox.fill", title: "一次性安装脚本",
                                  info: "部分 Steam 游戏附带第三方启动器、DirectX 或 VC++ 安装脚本。选择「下次启动时运行」会在进游戏前执行一次，随后自动恢复为「跳过」；如启动卡死可切为「跳过」直接进游戏。",
                                  options: [(true, "下次启动时运行"), (false, "跳过")],
                                  selection: Binding(get: { _ = installTick; return DockInstallers.runsNext(appID, prefix: AppModel.prefix) },
                                                     set: { DockInstallers.setRunsNext(appID, $0, prefix: AppModel.prefix); installTick += 1 }))
                        ActionRow(id: "gp-reinstall", symbol: "arrow.triangle.2.circlepath", title: "重新执行全部前置安装器",
                                  subtitle: reinstallNote,
                                  info: "清除已执行标记，使下次启动重新运行该游戏附带的所有前置安装程序（不会删除游戏文件）。",
                                  chevron: false) {
                            if let dock = MadeiraDock.games(drive: AppModel.driveC).first(where: { $0.id == appID }) ?? ExternalLibrary.shared.dockGame(appID: appID) {
                                let n = DockInstallers.forget(dock, drive: AppModel.driveC, prefix: AppModel.prefix)
                                reinstallNote = n > 0 ? "已重置：下次启动时将重新运行前置安装器。" : "暂无历史记录：下次启动时会自动补装缺失项。"
                                installTick += 1
                            } else { reinstallNote = "该游戏尚未通过 Steam 完成安装。" }
                        }
            }
        }
    }

    private func performanceSection(_ g: Game) -> some View {
        let s = g.settings ?? GameSettings()
        return VStack(alignment: .leading, spacing: 18) {
            SettingsGroup(title: "内存与显存") {
                OverrideRow(id: "gp-swap", symbol: "internaldrive.fill", title: "虚拟内存 Swap", value: s.swapMB, globalText: LaunchSettings.globalSwapMB == 0 ? "关闭" : "\(LaunchSettings.globalSwapMB / 1024) GB",
                            options: [(0, "关闭"), (1024, "1 GB"), (2048, "2 GB"), (3072, "3 GB"), (4096, "4 GB")]) { v in setting(g) { $0.swapMB = v } }
                OverrideRow(id: "gp-cover", symbol: "square.stack.3d.up.fill", title: "Swap 覆盖范围", value: s.swapCoverage, globalText: GameInfo.coverageName(GameFixes.fix(forSteamAppID: g.dockAppID ?? g.steamAppID)?.swapCoverage ?? LaunchSettings.globalSwapCoverage),
                            options: [("", "大块（8 MB+）"), ("blocks", "1 MB+ 全部块"), ("wide", "1 MB+ 及溢出（推荐）"), ("broad", "广泛覆盖")]) { v in setting(g) { $0.swapCoverage = v } }
                OverrideRow(id: "gp-vram", symbol: "memorychip.fill", title: "虚拟显存上限", value: s.vramMB, globalText: LaunchSettings.globalVramMB == 0 ? "自动" : "\(LaunchSettings.globalVramMB) MB",
                            options: [(0, "自动"), (512, "512 MB"), (1024, "1 GB"), (1536, "1.5 GB"), (2048, "2 GB"), (3072, "3 GB"), (4096, "4 GB")]) { v in setting(g) { $0.vramMB = v } }
            }
            SettingsGroup(title: "性能与兼容") {
                OverrideRow(id: "gp-hot", symbol: "thermometer.high", title: "发热时保持性能模式", value: s.keepModeWhenHot, globalText: PowerManager.shared.ignoreHeat ? "开启" : "关闭",
                            options: [(true, "开启"), (false, "关闭")]) { v in setting(g) { $0.keepModeWhenHot = v } }
                OverrideRow(id: "gp-audio", symbol: "waveform", title: "音频缓冲", value: s.audioCushionMs, globalText: "\(SessionController.audioCushionMs) ms",
                            options: [(0, "关闭"), (40, "40 ms"), (80, "80 ms"), (160, "160 ms"), (300, "300 ms")]) { v in setting(g) { $0.audioCushionMs = v } }
                OverrideRow(id: "gp-math", symbol: "function", title: "精确着色器运算", value: s.preciseMath, globalText: SessionController.preciseMath ? "开启" : "关闭",
                            options: [(true, "开启"), (false, "关闭")]) { v in setting(g) { $0.preciseMath = v } }
                if g.dockAppID != nil {
                    OverrideRow(id: "gp-desk", symbol: "macwindow", title: "Wine 虚拟桌面显示", value: s.dockDesktop, globalText: SessionController.dockDesktop ? "开启" : "关闭",
                                options: [(true, "开启"), (false, "关闭")]) { v in setting(g) { $0.dockDesktop = v } }
                }
            }
        }
    }

    /// The line on the Controls door: what this game starts with.
    static func controlsSummary(_ g: Game) -> String {
        if g.followsDefaultControls { return "跟随默认：" + DefaultControls.current.kind.title }
        if g.activeBindSetID != nil { return "自定义按键方案" }
        if g.virtualPad == true { return "屏幕虚拟手柄" }
        return DefaultControls.current.touchLayout != nil ? DefaultControls.current.kind.title : "通用键鼠触控"
    }

    private func controlsSection(_ g: Game) -> some View {
        return VStack(alignment: .leading, spacing: 18) {
            SettingsGroup(title: "屏幕触控设置") {
                if !g.followsDefaultControls {
                    ActionRow(id: "gp-use-default", symbol: "arrow.uturn.backward", title: "恢复使用全局默认操控",
                              subtitle: "切回默认「\(DefaultControls.current.kind.title)」，该游戏已保存的自定义按键仍会保留。", chevron: false) {
                        model.update(g) { $0.ownControls = false; $0.virtualPad = nil; $0.activeBindSetID = nil }
                    }
                }
                let current = g.settings?.lookSensitivity ?? LaunchSettings.globalLookSensitivity
                SliderRow(id: "gp-look", symbol: "scope", title: "视角灵敏度" + (g.settings?.lookSensitivity == nil ? "（默认）" : ""),
                          value: Binding(get: { current }, set: { v in setting(g) { $0.lookSensitivity = v } }), range: LaunchSettings.lookRange, step: 0.1, format: { String(format: "%.1f\u{00D7}", $0) })
                if g.settings?.lookSensitivity != nil { ActionRow(id: "gp-look-reset", symbol: "arrow.counterclockwise", title: "恢复全局视角灵敏度", chevron: false) { setting(g) { $0.lookSensitivity = nil } } }
            }
        }
    }

    private func compatSection(_ g: Game) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsGroup(title: "运行表现统计") {
                if let badge = compat.badges[g.id], let overall = badge.overall {
                    ValueRow(id: "gp-cv", symbol: overall.verdict.symbol, title: overall.verdict.title, value: "\(overall.reports) 份报告", statusColor: overall.verdict.color)
                    Text("基于社区玩家在当前引擎版本上的实测反馈。").font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
                } else if let badge = compat.badges[g.id], let past = badge.past {
                    ValueRow(id: "gp-cv", symbol: past.symbol, title: past.text, value: "\(badge.earlier?.reports ?? 0) 份历史报告", statusColor: past.color)
                    Text(past.explanation).font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
                } else if let badge = compat.badges[g.id], badge.needsReview {
                    ValueRow(id: "gp-cv", symbol: "questionmark.circle.fill", title: "暂无新版报告", value: "引擎已更新")
                    Text("自历史 \(badge.earlier?.reports ?? 0) 份报告后引擎已升级，当前版本尚无结论。").font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
                } else if compat.isUntested(g) {
                    ValueRow(id: "gp-cv", symbol: "questionmark.circle.fill", title: "暂无测试报告", value: "0 份报告")
                    Text("目前尚无玩家反馈过这款游戏，游玩几分钟后即可提交首份报告。").font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
                } else {
                    ValueRow(id: "gp-cv", symbol: "questionmark.circle", title: "暂无该游戏的测试报告", value: "")
                }
            }
            SettingsGroup {
                ActionRow(id: "gp-reports", symbol: "list.bullet.rectangle", title: "查看详细社区报告") { ask { browsing = true } }
            }
        }
    }

    @ViewBuilder private func launchOptionsGroups(_ g: Game) -> some View {
        installsGroup(g)
        SettingsGroup(title: "启动参数") {
                TextFieldRow(id: "gp-args", symbol: "chevron.left.forwardslash.chevron.right", title: "自定义命令行参数", placeholder: "留空即可",
                             info: "传递给游戏主程序的额外命令行参数，多个参数以空格分隔。", monospaced: true,
                             text: Binding(get: { argsText }, set: { argsText = $0; let t = $0.trimmingCharacters(in: .whitespaces); if t != g.args { model.update(g) { $0.args = t } } }))
                ToggleRow(id: "gp-windows", symbol: "macwindow", title: "显示 Windows 普通窗口",
                          info: "用于显示启动器、安装器等普通桌面窗口，全屏 3D 游戏通常无需开启。",
                          isOn: Binding(get: { g.inDesktop == true }, set: { v in model.update(g) { $0.inDesktop = v ? true : nil } }))
            }
    }

    private func detailsSection(_ g: Game) -> some View {
        let relFmt: RelativeDateTimeFormatter = { let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "zh_CN"); return f }()
        return VStack(alignment: .leading, spacing: 18) {
            SettingsGroup(title: "关于此游戏") {
                ValueRow(id: "gp-last", symbol: "clock.fill", title: "最近游玩", value: g.lastPlayed.map { relFmt.localizedString(for: $0, relativeTo: Date()) } ?? "从未游玩")
                ValueRow(id: "gp-time", symbol: "hourglass", title: "累计时长", value: GameInfo.duration(g.playSeconds ?? 0))
                ValueRow(id: "gp-size", symbol: "internaldrive.fill", title: "磁盘占用", value: sizeText)
                ActionRow(id: "gp-exe", symbol: "terminal.fill", title: "启动程序（.exe）", subtitle: g.exe, detail: "更换",
                          info: "从该游戏目录内选择另一个可执行文件作为启动入口，保留所有存档与设置。") { changingProgram = true }
            }
            SettingsGroup(title: "本地文件") {
                if let id = g.dockAppID, let owned = steam.owned.first(where: { $0.id == id }) {
                    ActionRow(id: "gp-verify", symbol: "arrow.triangle.2.circlepath", title: "验证并更新游戏文件",
                              subtitle: steam.updateAvailable(owned) ? "Steam 有新版本更新，仅下载差异文件。" : "与 Steam 服务器比对完整性，自动补全缺失或损坏的文件。", chevron: false) { steam.verify(id) }
                    ActionRow(id: "gp-delete", symbol: "trash", title: "删除已下载的游戏文件", destructive: true, chevron: false) { ask { confirmDelete = true } }
                }
                ActionRow(id: "gp-remove", symbol: "minus.circle", title: "仅从游戏库移除", destructive: true, chevron: false) { ask { confirmRemove = true } }
            }
        }
    }

    // MARK: Helpers

    private func setting(_ g: Game, _ change: (inout GameSettings) -> Void) {
        model.update(g) { var s = $0.settings ?? GameSettings(); change(&s); $0.settings = s.isEmpty ? nil : s }
    }
}

/// A setting that follows the app-wide value until this game picks its own: the first choice is "默认（…）".
struct OverrideRow<T: Hashable>: View {
    let id: AnyHashable
    var symbol: String?
    let title: String
    var info: String?
    let value: T?
    let globalText: String
    let options: [(T, String)]
    let set: (T?) -> Void

    var body: some View {
        ChoiceRow(id: id, symbol: symbol, title: title, info: info,
                  options: [(nil as T?, "默认（\(globalText)）")] + options.map { (Optional($0.0), $0.1) },
                  selection: Binding(get: { value }, set: { set($0) }))
    }
}


/// A page opened from a game's page: its own title, a Back button, and one scroll of settings.
struct GameSubSheet<Content: View>: View {
    let title: String
    let scope: FocusScope
    let close: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            AmbientBackdrop(animated: false)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    PillButton(id: "sub-back", title: "返回", symbol: "chevron.left", action: close)
                    Text(title).font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                }
                .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 8)
                FocusScroll {
                    VStack(alignment: .leading, spacing: 18) { content }
                        .padding(.horizontal, 24).padding(.vertical, 14)
                        .frame(maxWidth: 820, alignment: .leading).frame(maxWidth: .infinity)
                }
            }
        }
        .navScope(scope)
        .onAppear { scope.onBack = close; scope.defaultFocus = "sub-back"; scope.focused = "sub-back" }
        .presentationBackground(Theme.background)
        .preferredColorScheme(Theme.scheme)
    }
}
