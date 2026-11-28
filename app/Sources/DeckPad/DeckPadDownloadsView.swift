// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — Dedicated Chinese Download Manager for iPad Pro
import SwiftUI

struct DeckPadDownloadsView: View {
    let metrics: DeckPadMetrics

    @ObservedObject private var steam = SteamStore.shared

    var body: some View {
        let items = Downloads.items()
        let activeCount = items.filter { $0.kind == .running }.count

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("下载管理")
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(items.isEmpty ? "当前没有正在进行的 Steam 游戏下载" : "共 \(items.count) 项任务，\(activeCount) 项正在下载中")
                            .font(.system(size: 13))
                            .foregroundStyle(DeckPadTheme.textSecondary)
                    }
                    Spacer()
                    if !items.isEmpty {
                        HStack(spacing: 10) {
                            Button { Downloads.pauseAll() } label: {
                                Label("全部暂停", systemImage: "pause.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(DeckPadTheme.cardElevated, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button { Downloads.resumeAll() } label: {
                                Label("全部继续", systemImage: "play.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(DeckPadTheme.accentGradient, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if items.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 46))
                            .foregroundStyle(DeckPadTheme.textMuted)
                        Text("暂无下载任务")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                        Text("前往顶部「Steam 库」选择你的游戏，即可直接高速下载到 iPad Pro 本地存储。")
                            .font(.system(size: 13))
                            .foregroundStyle(DeckPadTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 80)
                    .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                } else {
                    ForEach(items) { item in
                        downloadCard(item)
                    }
                }
            }
            .padding(.horizontal, metrics.horizontalPadding)
            .padding(.vertical, 24)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
    }

    private func downloadCard(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                if let url = item.art {
                    AsyncImage(url: url) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        Rectangle().fill(Color.white.opacity(0.08))
                    }
                    .frame(width: 124, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 12) {
                        Text(statusLabel(item))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(item.kind == .running ? DeckPadTheme.cyan : DeckPadTheme.textSecondary)
                        if item.progress.totalBytes > 0 {
                            Text("\(DeckPadFormat.bytes(item.progress.doneBytes)) / \(DeckPadFormat.bytes(item.progress.totalBytes))")
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(DeckPadTheme.textSecondary)
                        }
                        if item.kind == .running && item.progress.bytesPerSecond > 0 {
                            Text("\(DeckPadFormat.speed(item.progress.bytesPerSecond)) · 剩余 \(DeckPadFormat.eta(item.progress.secondsLeft))")
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(DeckPadTheme.emerald)
                        }
                    }
                    if let failure = item.failure {
                        Text(failure)
                            .font(.system(size: 12))
                            .foregroundStyle(DeckPadTheme.crimson)
                            .lineLimit(2)
                    }
                }

                Spacer()

                HStack(spacing: 8) {
                    if item.kind == .running {
                        controlBtn("pause.fill", tint: DeckPadTheme.amber) { Downloads.pause(item) }
                    } else if item.kind == .queued {
                        controlBtn("bolt.fill", tint: DeckPadTheme.cyan) { Downloads.startNow(item) }
                        controlBtn("pause.fill", tint: DeckPadTheme.amber) { Downloads.pause(item) }
                    } else {
                        controlBtn("play.fill", tint: DeckPadTheme.emerald) { Downloads.resume(item) }
                    }
                    controlBtn("xmark", tint: DeckPadTheme.crimson) { Downloads.cancel(item) }
                }
            }

            ProgressView(value: item.progress.fraction)
                .tint(item.kind == .running ? DeckPadTheme.cyan : DeckPadTheme.indigo)
        }
        .padding(18)
        .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
    }

    private func statusLabel(_ item: DownloadItem) -> String {
        switch item.kind {
        case .running: return "下载中 \(Int(item.progress.fraction * 100))%"
        case .queued: return "排队等待中"
        case .stopped: return item.failure != nil ? "已暂停（出错）" : "已暂停"
        case .ready: return "准备安装"
        case .installing: return "正在解压安装"
        }
    }

    private func controlBtn(_ symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.16), in: Circle())
        }
        .buttonStyle(.plain)
    }
}
