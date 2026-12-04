import SwiftUI

@main
struct GolfCaddyApp: App {
    @StateObject private var caddy = GolfCaddyManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(caddy)
                .task {
                    await caddy.bootstrap()
                }
        }
    }
}
