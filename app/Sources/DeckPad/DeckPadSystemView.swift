// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — M5 iPad Pro Engine Status Dashboard + Full Settings Hub
import SwiftUI

struct DeckPadSystemView: View {
    let metrics: DeckPadMetrics
    let onOpenSetup: () -> Void
    let onPairDevice: () -> Void
    let onImportPairing: () -> Void

    @EnvironmentObject var session: SessionController
    @State private var vcRuntime = VCRuntimeInstaller.shared
    @State private var hasPairing = BuiltinJIT.hasPairing

    var body: some View {
        VStack(spacing: 0) {
            // Top M5 iPad Pro Engine Readiness Deck
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("DeckPad 引擎与系统控制中心")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("底层架构：Madeira 运行时（FEX-Emu x86→ARM64 + Wine ARM64EC + DXMT/D3D12→Metal）")
                            .font(.system(size: 12))
                            .foregroundStyle(DeckPadTheme.textSecondary)
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        quickChip("首次配置向导", symbol: "checklist", tint: DeckPadTheme.cyan, action: onOpenSetup)
                        quickChip("本机配对 (iPadOS 27+)", symbol: "link.badge.plus", tint: DeckPadTheme.indigo, action: onPairDevice)
                        quickChip("导入配对文件", symbol: "doc.badge.plus", tint: DeckPadTheme.emerald, action: onImportPairing)
                    }
                }

                let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: metrics.isTabletWide ? 4 : 2)
                LazyVGrid(columns: cols, spacing: 14) {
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
                        value: vcRuntime.available ? "已就绪" : (vcRuntime.busy ? "下载中..." : "未下载"),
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
            .padding(.horizontal, metrics.horizontalPadding)
            .padding(.vertical, 16)
            .background(Color.black.opacity(0.24))

            Divider().overlay(DeckPadTheme.strokeSubtle)

            // Full fine-grained graphics / DXMT / controls / keyboard / mouse / storage settings underneath
            SettingsScreen()
        }
        .onAppear {
            hasPairing = BuiltinJIT.hasPairing
            session.refreshJIT()
        }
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
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1))
    }

    private func quickChip(_ title: String, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(tint.opacity(0.15), in: Capsule())
                .overlay(Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
