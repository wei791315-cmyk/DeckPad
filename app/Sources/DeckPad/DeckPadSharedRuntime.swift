// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — One-tap pre-installer for Steamworks Common Redistributables (App 228980)
import Foundation
import Observation

@MainActor
@Observable
final class DeckPadSharedRuntimeInstaller {
    static let shared = DeckPadSharedRuntimeInstaller()

    enum Phase: Equatable {
        case idle
        case downloading(Double, String)
        case failed(String)
    }

    private(set) var installed: Bool = false
    private(set) var phase: Phase = .idle

    var busy: Bool {
        if case .downloading = phase { return true }
        return false
    }

    private init() {
        refresh()
    }

    func refresh() {
        let steamApps = SteamInstallPaths.steamApps(drive: AppModel.driveC)
        installed = SteamSharedApps.isInstalled(appID: SteamSharedApps.commonRedistributables, steamApps: steamApps)
    }

    func install() async {
        guard !busy else { return }
        guard SteamSignIn.isSignedIn else {
            phase = .failed("请先登录 Steam 账号后再下载公共运行库。")
            return
        }
        let steamApps = SteamInstallPaths.steamApps(drive: AppModel.driveC)
        let appID = SteamSharedApps.commonRedistributables
        let name = SteamSharedApps.known[appID] ?? "Steamworks Common Redistributables"
        phase = .downloading(0, "正在连接 Steam 服务器...")
        do {
            try FileManager.default.createDirectory(at: steamApps.appendingPathComponent("common", isDirectory: true), withIntermediateDirectories: true)
            _ = try await SteamService.shared.install(appID: appID, name: name, steamApps: steamApps) { [weak self] progress in
                let fraction = min(max(progress.fraction, 0), 1)
                let label: String
                if progress.totalBytes > 0 {
                    label = "正在下载 Steamworks 公共运行库：\(Int((fraction * 100).rounded()))%"
                } else {
                    label = "正在拉取 Steamworks 公共运行库清单..."
                }
                self?.phase = .downloading(fraction, label)
            }
            refresh()
            if installed {
                UserDefaults.standard.set(false, forKey: SessionController.needsSharedAppsKey)
                phase = .idle
                LogStore.shared.log("[shared-apps] \(name) installed from DeckPad UI", level: .success)
            } else {
                phase = .failed("下载完成但未检测到完整清单，请保持加速器开启后重试。")
            }
        } catch {
            let reason = (error as? SteamContentError)?.message ?? ErrorText.plain(error)
            phase = .failed("下载失败：\(reason)（请先开启 Steam 加速器，下完后再切 LocalDevVPN 启动游戏）")
            LogStore.shared.log("[shared-apps] DeckPad UI install failed: \(reason)", level: .error)
        }
    }
}
