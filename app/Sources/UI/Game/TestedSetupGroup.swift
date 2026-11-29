// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 The Porthole authors. See LICENSE.
import SwiftUI

/// On the Performance page of a game Madeira has a tested setup for: what it contains, and one button to use it. Nothing changes until the person chooses; Undo brings the
/// previous engine lines and settings back.
struct TestedSetupGroup: View {
    let gameID: UUID
    @EnvironmentObject var model: AppModel
    @State private var confirm = false

    private var game: Game? { model.games.first { $0.id == gameID } }

    var body: some View {
        if let g = game, let rec = GameTestedSetup.recommendation(for: g) {
            let plan = GameTestedSetup.plan(rec)
            let mine = GameTestedSetup.ownSetup(for: rec)
            SettingsGroup(title: mine == nil ? "Madeira 官方实测配置" : "DeckPad 官方实测配置") {
                Text(mine.map { "已在 \($0.tested) 实测验证适用于《\(rec.title)》。如游戏启动异常或卡顿建议一键应用，效果不佳可随时撤销。" }
                     ?? "Madeira 引擎团队实测适用于《\(rec.title)》的专用参数，如启动黑屏或闪退可一键应用，随时可撤销。")
                    .font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
                ValueRow(id: "ts-lines", symbol: "text.alignleft", title: "引擎参数行数", value: "\(plan.lines) 行")
                if !plan.applied.isEmpty {
                    ValueRow(id: "ts-switches", symbol: "slider.horizontal.3", title: "同步调整项", value: plan.applied.joined(separator: "、"))
                }
                if !plan.skipped.isEmpty {
                    Text("未覆盖项（由 DeckPad 独立管理）：" + plan.skipped.joined(separator: "；") + "。").font(.footnote).foregroundStyle(Theme.textDim).padding(.horizontal, 6)
                }
                ActionRow(id: "ts-apply", symbol: "checkmark.circle.fill", title: "一键应用实测配置",
                          subtitle: (g.engine?.config ?? "").isEmpty ? "仅对当前游戏生效，可随时撤销" : "将替换当前游戏的自定义引擎参数，可随时撤销", chevron: false, prominent: true) { confirm = true }
                if g.testedSetupUndo != nil {
                    ActionRow(id: "ts-undo", symbol: "arrow.uturn.backward", title: "撤销官方实测配置", subtitle: "恢复该游戏原有的引擎参数与设置", chevron: false) {
                        model.update(g) { game in
                            guard let undo = game.testedSetupUndo else { return }
                            game.engine = undo.engine; game.settings = undo.settings; game.testedSetupUndo = nil
                        }
                    }
                }
            }
            .confirm("应用官方实测配置？", message: (g.engine?.config ?? "").isEmpty ? "将为该游戏写入 \(plan.lines) 行引擎参数与上述开关，随时可撤销。"
                     : "将用 \(plan.lines) 行官方参数替换当前自定义参数，原有配置会自动备份供撤销。", confirmTitle: "确认应用", isPresented: $confirm) {
                model.update(g) { game in game.testedSetupUndo = GameTestedSetup.apply(rec, to: &game) }
            }
        }
    }
}
