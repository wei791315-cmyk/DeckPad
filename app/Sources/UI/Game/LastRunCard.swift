// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 The Porthole authors. See LICENSE.
import SwiftUI

/// On a game's page: what its last run says about itself (LastRun: the log read the way the automatic fixes read it), and a button that hands the game's own log, cleaned of
/// personal data, to the share sheet.
struct LastRunCard: View {
    let game: Game
    @ObservedObject private var store = LastRunStore.shared
    @State private var hasLog = false
    @State private var preparing = false
    @State private var failed = false
    @State private var shared: SharedGameLog?

    private struct SharedGameLog: Identifiable { let url: URL; var id: String { url.path } }

    var body: some View {
        let summary = store.summary(for: game.id)
        Group {
            if summary != nil || hasLog {
                SettingsGroup(title: "上次运行", note: summary.map(when)) {
                    if let summary {
                        Text(summary.headline).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Theme.text).padding(.horizontal, 6)
                        ForEach(Array(summary.details.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6).fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach((summary.docs ?? []).compactMap { DocsDiagnosis.entry(id: $0) }, id: \.id) { entry in
                            ActionRow(id: "gp-docs-\(entry.id)", symbol: "book", title: "可能原因：" + entry.short, subtitle: "查看详细说明与排查建议",
                                      info: "本次运行日志中出现了已知特征行，点击可查看对应排查文档。",
                                      chevron: false) { if let url = DocsDiagnosis.url(for: entry) { UIApplication.shared.open(url) } }
                        }
                    }
                    if hasLog {
                        ActionRow(id: "gp-share-log", symbol: "square.and.arrow.up", title: preparing ? "正在整理日志…" : "分享本次游戏日志",
                                  subtitle: failed ? "未能读取日志文件。" : "已自动脱敏隐藏账号名与个人路径",
                                  info: "将该游戏最近一次运行的完整日志分享到微信、隔空投送或文件 App，方便精准定位启动/黑屏问题。分享前会自动移除用户名、邮箱与公网 IP。",
                                  chevron: false) { share() }
                    }
                }
            }
        }
        .task(id: game.id) { hasLog = GameLogShare.latestLog(for: game) != nil }
        .sheet(item: $shared, onDismiss: nil) { file in ActivityView(items: [file.url]).onDisappear { try? FileManager.default.removeItem(at: file.url) } }
    }

    private func when(_ s: LastRun.Summary) -> String {
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .full; f.locale = Locale(identifier: "zh_CN")
        return "结束于 \(f.localizedString(for: s.at, relativeTo: Date()))"
    }

    private func share() {
        guard !preparing else { return }
        preparing = true; failed = false
        Task {
            let url = await GameLogShare.prepare(for: game)
            preparing = false
            if let url { shared = SharedGameLog(url: url) } else { failed = true }
        }
    }
}
