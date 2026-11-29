// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 The Porthole authors. See LICENSE.
import SwiftUI

/// At the top of a game's Performance section: how people who say this game works great have it set up, set against this game now, with one button to use it.
struct RecommendedSettingsGroup: View {
    let gameID: UUID
    @EnvironmentObject var model: AppModel
    @ObservedObject private var compat = CompatStore.shared
    @State private var state: Load = .idle
    @State private var confirm = false

    private enum Load: Equatable {
        case idle, loading, none, failed(String)
        case ready(Plan)
    }
    private typealias Plan = CommunitySettings.Plan

    private var game: Game? { model.games.first { $0.id == gameID } }

    var body: some View {
        if let g = game, compat.showBadges {
            SettingsGroup(title: "社区推荐配置") {
                content(g)
                if g.settingsUndo != nil {
                    ActionRow(id: "rec-undo", symbol: "arrow.uturn.backward", title: "撤销上次应用的推荐配置", subtitle: "将本游戏设置还原为修改前状态", chevron: false) { model.update(g) { RecommendedSettings.undo(&$0) }; state = .idle; Task { await load(g, force: true) } }
                }
            }
            .task { await load(g) }
            .confirm("应用这套推荐配置？", message: "仅修改当前游戏的设置，随时可一键撤销。", confirmTitle: "应用", isPresented: $confirm) {
                if case .ready(let plan) = state { model.update(g) { RecommendedSettings.apply(plan.changes, recommended: plan.recommended, to: &$0) }; state = .idle; Task { await load(g, force: true) } }
            }
        }
    }

    @ViewBuilder private func content(_ g: Game) -> some View {
        switch state {
        case .idle, .loading:
            HStack { ProgressView(); Text("正在查询其他玩家的流畅配置…").foregroundStyle(Theme.textDim) }.padding(.horizontal, 6)
        case .none:
            Text("目前还没有流畅运行该游戏的玩家分享配置，欢迎测试后分享帮助他人。").font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
        case .failed(let why):
            Text(why).font(.footnote).foregroundStyle(Theme.warn).padding(.horizontal, 6)
        case .ready(let plan):
            if plan.changes.isEmpty {
                Text("当前游戏的配置已与 \(plan.reports) 位流畅运行的玩家主流设置一致。").font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
            } else {
                Text("多数（共 \(plan.reports) 份\(plan.earlierEngine ? "旧版引擎" : "")好评报告）玩家使用如下参数：").font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
                ForEach(plan.changes) { c in
                    ValueRow(id: "rec-\(c.key)", symbol: "arrow.right.circle.fill", title: c.title, value: "\(c.from) → \(c.to)（\(c.count)/\(plan.reports)）")
                }
                ActionRow(id: "rec-apply", symbol: "checkmark.circle.fill", title: "一键应用这 \(plan.changes.count) 项推荐设置", subtitle: "仅对当前游戏生效，可随时撤销", chevron: false, prominent: true) { confirm = true }
            }
        }
    }

    private func load(_ g: Game, force: Bool = false) async {
        if !force, state != .idle { return }
        state = .loading
        do { state = try await CommunitySettings.load(for: g).map { .ready($0) } ?? .none } catch { state = .failed(ErrorText.plain(error)) }
    }
}
