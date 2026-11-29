// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 The Porthole authors. See LICENSE.
import SwiftUI

/// Walks the person through getting a pairing file from this iPhone itself (iOS 27 and later).
struct PairOnDeviceView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pairing = OnDevicePairing.shared

    @State private var scope = FocusScope()

    var body: some View {
        KitSheet(title: "本机配对 (iPadOS 27+)", closeTitle: "完成", closeSymbol: "checkmark", scope: scope, defaultFocus: "pair-main", close: { if pairing.isRunning { pairing.cancel() }; dismiss() }) {
            VStack(alignment: .leading, spacing: 16) {
                if !OnDevicePairing.isSupported { unsupported }
                else {
                    steps
                    status
                    if let note = pairing.note { Text("本次尝试未成功：\(note)").font(.footnote).foregroundStyle(Theme.warn).padding(.horizontal, 6) }
                    controls
                    if !pairing.trace.isEmpty { details }
                    HStack(spacing: 2) {
                        Text("需要 iPadOS / iOS 27 及以上版本").font(.footnote).foregroundStyle(Theme.textDim)
                        InfoButton(id: "pair-info", title: "配对前说明", text: "需要 iPadOS/iOS 27 及以上系统、开启 Wi-Fi，并允许 DeckPad 访问「本地网络」（首次会弹窗询问）。\n\n\(PairingCredits.text)")
                    }.padding(.horizontal, 6)
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
        }
        .onChange(of: isDone) { _, done in if done { scope.focused = "pair-main" } }
    }

    @State private var showDetails = false
    private var details: some View {
        SettingsGroup(title: "诊断详情") {
            ToggleRow(id: "pair-details", symbol: "ladybug.fill", title: "显示详细握手日志", isOn: $showDetails)
            if showDetails {
                Text(pairing.trace.joined(separator: "\n")).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.textDim).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
                ActionRow(id: "pair-copy", symbol: "doc.on.doc", title: "复制日志", chevron: false) { UIPasteboard.general.string = pairing.trace.joined(separator: "\n") }
            }
        }
    }

    private var unsupported: some View {
        SettingsGroup {
            ValueRow(id: "pair-unsupported", symbol: "exclamationmark.triangle.fill", title: "需要 iPadOS / iOS 27 或更高版本", value: "")
            RowBase(id: "pair-older", symbol: "desktopcomputer", title: "旧版本系统配对方式", subtitle: "通过电脑生成配对文件并导入", info: "可在电脑上使用 iloader 或 Jitterbug 生成配对文件后，在「系统与引擎」点「导入配对文件」。", action: {}) { EmptyView() }
        }
    }

    private var steps: some View {
        SettingsGroup {
            step(1, "先点下方「开始配对」，弹窗询问本地网络权限时点「允许」。", active: pairing.phase == .idle || pairing.phase == .starting)
            step(2, "保持本页转圈，切到系统「设置 › 隐私与安全性 › 开发者模式 › 与 \(OnDevicePairing.hostName) 配对」。", active: pairing.phase == .waiting)
            step(3, "点完后顶部通知或此处会弹出 6 位配对码，将其输入「设置」的输入框中。", active: isShowingPIN)
            step(4, "配对完成后切回 DeckPad，配对凭证会自动保存。", active: isDone)
        }
    }

    private func step(_ n: Int, _ text: String, active: Bool) -> some View {
        RowBase(id: "pair-step-\(n)", title: text, action: {}) {
            Text("\(n)").font(.footnote.weight(.bold)).foregroundStyle(active ? Theme.onAccent : Theme.textDim)
                .frame(width: 26, height: 26).background(active ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.panelHigh), in: Circle())
        }
        .opacity(active ? 1 : 0.6)
    }

    private var isShowingPIN: Bool { if case .showPIN = pairing.phase { true } else { false } }
    private var isDone: Bool { if case .success = pairing.phase { true } else { false } }

    @ViewBuilder private var status: some View {
        switch pairing.phase {
        case .idle: EmptyView()
        case .starting: HStack(spacing: 10) { ProgressView().tint(Theme.accent); Text("正在启动本机配对服务…").foregroundStyle(Theme.textDim) }.padding(.horizontal, 6)
        case .waiting:
            HStack(spacing: 10) { ProgressView().tint(Theme.accent); Text("已就绪（请勿关闭）：现在切到系统「设置 → 开发者模式」点击「与 \(OnDevicePairing.hostName) 配对」，6 位配对码会随后弹出。").foregroundStyle(Theme.text) }.font(.subheadline).padding(.horizontal, 6)
        case .showPIN(let pin):
            VStack(spacing: 6) {
                Text("请在系统「设置」中输入此 6 位配对码").font(.footnote).foregroundStyle(Theme.textDim)
                Text(pin).font(.system(size: 52, weight: .bold, design: .monospaced)).tracking(6).foregroundStyle(Theme.accent).shadow(color: Theme.accent.opacity(0.5 * Theme.glowStrength), radius: 12)
            }.frame(maxWidth: .infinity).padding(16).background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        case .success(let name):
            Label("已成功与 \(name.trimmingCharacters(in: .whitespaces)) 配对，凭证已保存。", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.good).font(.subheadline.weight(.semibold)).padding(.horizontal, 6)
        case .failed(let why):
            Text(why).font(.subheadline).foregroundStyle(Theme.bad).padding(.horizontal, 6)
        }
    }

    @ViewBuilder private var controls: some View {
        switch pairing.phase {
        case .idle, .failed: PillButton(id: "pair-main", title: "开始配对", symbol: "play.fill", style: .primary) { pairing.start() }
        case .starting, .waiting, .showPIN: PillButton(id: "pair-main", title: "取消", symbol: "xmark") { pairing.cancel() }
        case .success: PillButton(id: "pair-main", title: "完成", symbol: "checkmark", style: .primary) { dismiss() }
        }
    }
}
