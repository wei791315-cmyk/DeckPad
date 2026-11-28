// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 The Porthole authors. See LICENSE.
import SwiftUI

@main
struct F4App: App {
    @StateObject private var model = AppModel.shared
    @State private var updates = UpdateService()
    @UIApplicationDelegateAdaptor(OrientationDelegate.self) private var orientationDelegate

    init() {
        PointerScrollEverywhere.install()          // every scroll view takes a mouse: wheel, trackpad and press-and-drag
        OnDevicePairing.registerBackgroundTask()
        ExternalDisplay.shared.start()             // a TV or monitor connected with a cable gets the game's picture (Settings > Display > Other screens)
        // The download card's buttons run here, possibly before any window exists.
        DownloadActivityBridge.handler = { action, store in
            DispatchQueue.main.async { DownloadActivity.shared.handle(action, store: store) }
        }
        DispatchQueue.main.async { DownloadActivity.shared.cleanUp() }
        // Support both -deckpadURL and -portholeURL launch arguments from devicectl / shortcuts.
        let args = CommandLine.arguments
        if let i = args.firstIndex(where: { $0 == "-deckpadURL" || $0 == "-portholeURL" }), i + 1 < args.count, let url = URL(string: args[i + 1]) {
            DispatchQueue.main.async { ShortcutRouter.handle(url, fromComputer: true) }
        }
    }
    var body: some Scene {
        WindowGroup {
            DeckPadRootView()
                .tint(DeckPadTheme.cyan)
                .environmentObject(model)
                .environmentObject(model.session)
                .environment(updates)
                .onOpenURL { ShortcutRouter.handle($0) }
        }
    }
}
