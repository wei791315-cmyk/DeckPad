// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — Standalone iPad Pro Steam Local Gaming Shell (powered by Madeira/Porthole runtime)
import SwiftUI

/// Visual design system crafted for 13-inch iPad Pro (M5 OLED 4:3) inspired by console Big Picture aesthetics.
enum DeckPadTheme {
    static let bgObsidian = Color(red: 0.035, green: 0.055, blue: 0.095)
    static let bgMidnight = Color(red: 0.065, green: 0.105, blue: 0.175)
    static let cardSurface = Color(red: 0.095, green: 0.135, blue: 0.210).opacity(0.84)
    static let cardElevated = Color(red: 0.125, green: 0.175, blue: 0.270).opacity(0.92)
    static let strokeSubtle = Color.white.opacity(0.11)
    static let strokeFocus = Color(red: 0.22, green: 0.74, blue: 0.97)
    static let cyan = Color(red: 0.22, green: 0.74, blue: 0.97)
    static let indigo = Color(red: 0.51, green: 0.55, blue: 0.97)
    static let emerald = Color(red: 0.20, green: 0.83, blue: 0.60)
    static let amber = Color(red: 0.98, green: 0.75, blue: 0.14)
    static let crimson = Color(red: 0.97, green: 0.44, blue: 0.44)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.68)
    static let textMuted = Color.white.opacity(0.45)

    static let accentGradient = LinearGradient(
        colors: [cyan, indigo],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let canvasGradient = LinearGradient(
        colors: [bgMidnight, bgObsidian, Color(red: 0.02, green: 0.03, blue: 0.055)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// Responsive geometry tailored for 13-inch iPad Pro (4:3 OLED: ~1376x1032 pt landscape, ~1032x1376 pt portrait).
struct DeckPadMetrics {
    let size: CGSize

    var isIPadPro13Landscape: Bool { size.width >= 1120 }
    var isTabletWide: Bool { size.width >= 820 }
    var isCompact: Bool { size.width < 680 }

    /// 4 columns on 13-inch iPad Pro landscape, 3 on portrait iPad, 2 on compact screens.
    var gridColumns: Int {
        if size.width >= 1120 { return 4 }
        if size.width >= 760 { return 3 }
        return 2
    }

    /// Hero spotlight leaves room for the first row of library cards on 13-inch 4:3 displays.
    var heroHeight: CGFloat {
        if isIPadPro13Landscape { return min(420, max(340, size.height * 0.41)) }
        if isTabletWide { return min(360, max(290, size.height * 0.34)) }
        return 260
    }

    var horizontalPadding: CGFloat {
        if isIPadPro13Landscape { return 36 }
        if isTabletWide { return 24 }
        return 16
    }

    var gridSpacing: CGFloat {
        isIPadPro13Landscape ? 20 : 14
    }
}

/// Asynchronous game artwork view powered by the real Steam/local AppArt loader.
struct DeckPadArtworkView: View {
    let gameID: UUID
    let kind: ArtKind
    var fallbackTitle: String = ""

    @State private var image: UIImage?
    @State private var loadedKey: String = ""

    private var requestKey: String { "\(gameID.uuidString)-\(kind == .hero ? "hero" : "header")" }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.09, green: 0.14, blue: 0.24),
                    Color(red: 0.04, green: 0.06, blue: 0.11)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity.animation(.easeInOut(duration: 0.22)))
            } else if !fallbackTitle.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(DeckPadTheme.accentGradient)
                    Text(fallbackTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DeckPadTheme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
            }
        }
        .clipped()
        .task(id: requestKey) {
            guard loadedKey != requestKey else { return }
            let fetched = await AppArt.loader(gameID, kind)
            await MainActor.run {
                self.image = fetched
                self.loadedKey = requestKey
            }
        }
    }
}

/// Chinese-friendly formatting utilities for file sizes, download speed, and playtime.
enum DeckPadFormat {
    static func bytes(_ count: UInt64) -> String {
        let b = Double(count)
        if b >= 1_073_741_824 { return String(format: "%.2f GB", b / 1_073_741_824) }
        if b >= 1_048_576 { return String(format: "%.1f MB", b / 1_048_576) }
        if b >= 1024 { return String(format: "%.0f KB", b / 1024) }
        return "\(count) B"
    }

    static func speed(_ bytesPerSec: Double) -> String {
        guard bytesPerSec > 0 else { return "0 KB/s" }
        if bytesPerSec >= 1_048_576 { return String(format: "%.1f MB/s", bytesPerSec / 1_048_576) }
        return String(format: "%.0f KB/s", bytesPerSec / 1024)
    }

    static func eta(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite, seconds > 0 else { return "计算中..." }
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return "约 \(h) 小时 \(m) 分" }
        if m > 0 { return "约 \(m) 分 \(s) 秒" }
        return "约 \(s) 秒"
    }

    static func playtime(_ seconds: Double?) -> String {
        guard let seconds, seconds >= 60 else { return "尚未记录时长" }
        let mins = Int(seconds / 60)
        if mins < 60 { return "已游玩 \(mins) 分钟" }
        let hours = Double(mins) / 60.0
        return String(format: "已游玩 %.1f 小时", hours)
    }

    static func lastPlayed(_ date: Date?) -> String {
        guard let date else { return "尚未启动" }
        let fmt = RelativeDateTimeFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.unitsStyle = .short
        return "最近游玩：" + fmt.localizedString(for: date, relativeTo: Date())
    }
}
