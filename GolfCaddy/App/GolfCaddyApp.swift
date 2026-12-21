import SwiftUI
import AppIntents

@main
struct GolfCaddyApp: App {
    @StateObject private var caddy = GolfCaddyManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(caddy)
                .task {
                    GolfCaddyShortcuts.updateAppShortcutParameters()
                    await caddy.bootstrap()
                }
        }
    }
}
