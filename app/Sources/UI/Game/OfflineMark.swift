// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 The Porthole authors. See LICENSE.
import SwiftUI

/// Game page, Play: whether a Steam game that Valve's client starts can start without a connection (DockOffline.Mark). Steam's offline sign-in belongs to the account: once Valve's
/// client has reported that it can sign the account in offline, every installed game can start that way, and the client answers the licence question from the list it cached. Only a
/// game whose per-user program Steam prepares on its first start still needs that one start online. Tapping the row explains it; an offline start is always Steam's decision at that moment.
struct OfflineMarkRow: View {
    let appID: Int
    @State private var explain = false
    /// The game's install record lists per-user executables (read once; it scans the library).
    @State private var preparedOnline = false
    /// Bumped when the note of the last online start changes, so the row redraws.
    @State private var tick = 0

    var body: some View {
        let mark = DockOffline.mark(appID, preparedOnline: preparedOnline)
        let ready: Bool = { if case .ready = mark { return true } else { return false } }()
        ValueRow(id: "gp-offline", symbol: ready ? "checkmark.circle.fill" : "wifi.exclamationmark", title: "离线游玩", value: Self.line(mark),
                 statusColor: ready ? Theme.good : nil) { explain = true }
            .id(tick)
            .task { preparedOnline = MadeiraDock.games(drive: AppModel.driveC).first { $0.id == appID }?.customExecutables ?? false }
            .onReceive(NotificationCenter.default.publisher(for: DockOffline.changed)) { _ in tick += 1 }
            .alert(ready ? "支持离线游玩" : "暂未就绪离线游玩", isPresented: $explain) {
                Button("知道了", role: .cancel) {}
            } message: { Text(Self.explanation(mark)) }
    }

    static func line(_ mark: DockOffline.Mark) -> String {
        switch mark {
        case .ready: return "已就绪"
        case .needsFirstStart: return "需联网首启一次"
        case .needsOnline: return "需先联网启动过任意游戏"
        }
    }

    static func explanation(_ mark: DockOffline.Mark) -> String {
        switch mark {
        case .ready(let saved):
            let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateStyle = .medium; f.timeStyle = .none
            return "Steam 已于 \(f.string(from: saved)) 在本机保存了离线凭证。断网或开启 LocalDevVPN 无法连上 Steam 时，DeckPad 会自动请求 Steam 离线启动游戏并核验本地授权缓存（离线凭证有效期过后需重新联网启动一次；纯联机游戏仍需网络）。"
        case .needsFirstStart:
            return "账号已支持离线登录，但这款游戏首次启动需联网生成专属可执行文件，请先联网启动一次。"
        case .needsOnline:
            return "本机尚未保存 Steam 离线凭证。请先在可连接 Steam 的网络环境下通过 Steam 模式启动任意一款游戏，之后即可离线启动已安装游戏。"
        }
    }
}
