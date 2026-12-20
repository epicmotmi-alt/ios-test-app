import SwiftUI

@main
struct LaqtaApp: App {
    @StateObject private var settings = SettingsStore()
    @StateObject private var saved = SavedStore()
    @StateObject private var history = HistoryStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(saved)
                .environmentObject(history)
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(settings.appearance.colorScheme)
        }
    }
}
