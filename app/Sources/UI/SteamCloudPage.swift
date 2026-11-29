// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 The Porthole authors. See LICENSE.
import SwiftUI

/// The page a game's "Steam Cloud" door opens: bring this game's saves down from Steam, or send the ones changed on this device up. Both only run when the person taps, and only
/// while no game is running (the game's Steam client holds the account's one online sign-in then).
@MainActor
final class SteamCloudActions: ObservableObject {
    private static var all: [Int: SteamCloudActions] = [:]
    /// One per game, so the card on the game's page and the page it opens show the same state.
    static func forApp(_ appID: Int) -> SteamCloudActions {
        if let existing = all[appID] { return existing }
        let made = SteamCloudActions(); all[appID] = made; return made
    }

    @Published var preview: SteamCloudPreview?
    @Published var checking = false
    @Published var checkFailure: String?
    private var checkedAt = Date.distantPast
    @Published var busy = false
    @Published var progress = ""
    @Published var lines: [String] = []
    @Published var failure: String?

    /// The folder the game lives in, when it is on the device itself (a game on an SSD is not reachable from here; its "game folder" files are skipped).
    static func installFolder(appID: Int) -> URL? {
        guard let game = MadeiraDock.games(drive: AppModel.driveC).first(where: { $0.id == appID }), game.storageID == SteamStorageLibrary.internalID else { return nil }
        return SteamInstallPaths.common(drive: AppModel.driveC).appendingPathComponent(game.installDir, isDirectory: true)
    }

    /// Looks at both sides and lists what Upload and Download would do. Sends and writes nothing. `maxAge` skips the look when one was made that recently.
    func refresh(appID: Int, maxAge: TimeInterval = 0) {
        guard !busy, !checking, Date().timeIntervalSince(checkedAt) > maxAge, !SteamService.shared.connectionHeld else { return }
        checking = true; checkFailure = nil
        Task {
            do {
                preview = try await SteamService.shared.cloudPreview(appID: appID, driveC: AppModel.driveC, installFolder: Self.installFolder(appID: appID))
                checkedAt = Date()
            } catch { checkFailure = (error as? SteamContentError)?.message ?? SteamSignIn.message(error) }
            checking = false
        }
    }

    /// How many files wait, for the card's right edge; nil when nothing does.
    var cardCount: String? {
        guard let preview, !preview.isInStep else { return nil }
        return String(preview.toUpload.count + preview.toDownload.count + preview.conflicts.count)
    }

    /// The short line the card on the game's page shows.
    var cardLine: String {
        if checking && preview == nil { return "正在检查云存档…" }
        if let preview { return preview.summary }
        return checkFailure == nil ? "比对本机与 Steam 云存档" : "点击重试"
    }

    func download(appID: Int) {
        run(appID, "正在获取 Steam 云端存档…") { [self] in
            let report = try await SteamService.shared.cloudDownload(appID: appID, driveC: AppModel.driveC, installFolder: Self.installFolder(appID: appID)) { done, total, name in
                Task { @MainActor in self.progress = "\(name)（\(done)/\(total)）" }
            }
            var out: [String] = []
            out.append(report.downloaded.isEmpty ? "没有需要下载的新存档。" : "已下载 \(report.downloaded.count) 个存档文件。")
            if report.upToDate > 0 { out.append("有 \(report.upToDate) 个文件本机已为最新。") }
            if !report.keptNewerLocal.isEmpty { out.append("有 \(report.keptNewerLocal.count) 个本机较新文件已保留，可点上传同步到云端。") }
            if !report.conflicts.isEmpty { out.append("有 \(report.conflicts.count) 个文件在双端均有修改，已保持原样未覆盖。") }
            if !report.failed.isEmpty { out.append("有 \(report.failed.count) 个文件下载失败。") }
            return out
        }
    }

    func upload(appID: Int) {
        run(appID, "正在扫描本机存档…") { [self] in
            let report = try await SteamService.shared.cloudUpload(appID: appID, driveC: AppModel.driveC, installFolder: Self.installFolder(appID: appID), machineName: "DeckPad (\(UIDevice.current.model))") { done, total, name in
                Task { @MainActor in self.progress = "\(name)（\(done)/\(total)）" }
            }
            var out: [String] = []
            if !report.uploaded.isEmpty { out.append("已上传 \(report.uploaded.count) 个存档文件至 Steam 云端。") }
            else if report.failed.isEmpty && report.conflicts.isEmpty { out.append("无需上传：Steam 云端已与本机一致。") }
            if !report.cloudNewer.isEmpty { out.append("有 \(report.cloudNewer.count) 个云端较新文件，可点下载获取。") }
            if !report.conflicts.isEmpty { out.append("有 \(report.conflicts.count) 个文件双端冲突，未覆盖。") }
            if !report.failed.isEmpty { out.append("有 \(report.failed.count) 个文件上传失败，请稍后重试。") }
            return out
        }
    }

    private func run(_ appID: Int, _ start: String, _ work: @escaping () async throws -> [String]) {
        guard !busy else { return }
        busy = true; failure = nil; lines = []; progress = start
        Task {
            do { lines = try await work() }
            catch { failure = (error as? SteamContentError)?.message ?? SteamSignIn.message(error) }
            busy = false; progress = ""
            refresh(appID: appID)
        }
    }
}

/// The row on a game's page that opens the Steam Cloud page. It shows what a sync would do, so the state of the saves is visible without opening anything.
struct SteamCloudCard: View {
    let appID: Int
    @ObservedObject var store: SteamStore
    let open: () -> Void
    @ObservedObject private var actions: SteamCloudActions

    init(appID: Int, store: SteamStore, open: @escaping () -> Void) {
        self.appID = appID; self.store = store; self.open = open
        _actions = ObservedObject(wrappedValue: SteamCloudActions.forApp(appID))
    }

    var body: some View {
        SettingsGroup(title: "存档") {
            ActionRow(id: "gp-cloud", symbol: "icloud.fill", title: "Steam 云存档",
                      subtitle: actions.cardLine, detail: actions.cardCount,
                      info: "让本机存档与 Steam 云端保持同步，方便在电脑与 iPad 间无缝续玩。点击查看待上传与待下载文件。") { open() }
        }
        .task(id: store.signedIn) { if store.signedIn { actions.refresh(appID: appID, maxAge: 20) } }
    }
}

struct SteamCloudContent: View {
    let appID: Int
    let name: String
    @ObservedObject var store: SteamStore
    @ObservedObject private var actions: SteamCloudActions

    init(appID: Int, name: String, store: SteamStore) {
        self.appID = appID; self.name = name; self.store = store
        _actions = ObservedObject(wrappedValue: SteamCloudActions.forApp(appID))
    }

    private static func size(_ bytes: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }

    @ViewBuilder private func fileList(_ title: String, _ items: [SteamCloudPreviewItem], note: String? = nil) -> some View {
        if !items.isEmpty {
            SettingsGroup(title: "\(title)（\(items.count)）", note: note) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(items.prefix(25)) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(item.display).font(.footnote).foregroundStyle(Theme.text).lineLimit(2).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text(Self.size(item.size)).font(.footnote).foregroundStyle(Theme.textDim)
                        }
                    }
                    if items.count > 25 { Text("其余 \(items.count - 25) 个文件未展开").font(.footnote).foregroundStyle(Theme.textDim) }
                }
                .padding(.horizontal, 6)
            }
        }
    }

    var body: some View {
        let held = SteamService.shared.connectionHeld
        let preview = actions.preview
        let idle = !(actions.busy || actions.checking || held || !store.signedIn)
        VStack(alignment: .leading, spacing: 18) {
            SettingsGroup(title: "Steam 云存档", note: "对比《\(name)》本机与 Steam 云端存档差异，点击下方按钮才会执行传输。") {
                if actions.checking && preview == nil {
                    HStack(spacing: 10) { ProgressView().tint(Theme.accent); Text("正在比对云端存档…").font(.footnote).foregroundStyle(Theme.textDim) }.padding(.horizontal, 6)
                } else if let preview {
                    Text(preview.summary).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(preview.isInStep ? Theme.text : Theme.accent).padding(.horizontal, 6)
                }
                if let message = actions.checkFailure { Text(message).font(.footnote).foregroundStyle(Theme.warn).padding(.horizontal, 6) }
            }
            fileList("待上传", preview?.toUpload ?? [], note: "本机新增或有修改、尚未上传到 Steam 的存档。")
            fileList("待下载", preview?.toDownload ?? [], note: "云端存在且本机缺失或版本较旧的存档。")
            fileList("双端冲突", preview?.conflicts ?? [], note: "本机与云端均有修改，自动保留双方副本不做覆盖。")
            SettingsGroup {
                ActionRow(id: "cloud-up", symbol: "icloud.and.arrow.up", title: preview.map { $0.toUpload.isEmpty ? "上传存档到 Steam" : "上传 \($0.toUpload.count) 个文件到 Steam" } ?? "上传存档到 Steam",
                          subtitle: "将本机修改同步到云端",
                          info: "将本机有变动的存档上传到 Steam 云端，未变动文件会自动跳过，不会删除云端已有文件。",
                          chevron: false) { actions.upload(appID: appID) }
                    .disabled(!idle || preview?.toUpload.isEmpty == true)
                ActionRow(id: "cloud-down", symbol: "icloud.and.arrow.down", title: preview.map { $0.toDownload.isEmpty ? "从 Steam 下载存档" : "从 Steam 下载 \($0.toDownload.count) 个文件" } ?? "从 Steam 下载存档",
                          subtitle: "把云端最新存档同步到本机",
                          info: "从 Steam 云端拉取存档。本机较新文件不会被覆盖，旧文件替换前会自动备份为 .porthole-backup。",
                          chevron: false) { actions.download(appID: appID) }
                    .disabled(!idle || preview?.toDownload.isEmpty == true)
                ActionRow(id: "cloud-check", symbol: "arrow.clockwise", title: "重新比对", subtitle: "刷新本机与云端状态", chevron: false) { actions.refresh(appID: appID) }
                    .disabled(!idle)
            }
            if actions.busy {
                HStack(spacing: 10) { ProgressView().tint(Theme.accent); Text(actions.progress).font(.footnote).foregroundStyle(Theme.textDim).lineLimit(2) }.padding(.horizontal, 6)
            }
            if let failure = actions.failure { Text(failure).font(.footnote).foregroundStyle(Theme.warn).padding(.horizontal, 6) }
            ForEach(actions.lines, id: \.self) { Text($0).font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6) }
            if held { Text("当前有游戏正在运行并占用 Steam 登录会话，请先关闭游戏再操作。").font(.footnote).foregroundStyle(Theme.warn).padding(.horizontal, 6) }
            if !store.signedIn { Text("请先在「Steam 库」登录你的 Steam 账号。").font(.footnote).foregroundStyle(Theme.warn).padding(.horizontal, 6) }
            Text("同步前请先正常退出游戏，确保最新存档已写入本地。")
                .font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
        }
        .task { if store.signedIn { actions.refresh(appID: appID, maxAge: 5) } }
    }
}
