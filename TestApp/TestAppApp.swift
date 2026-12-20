import SwiftUI

@main
struct HissnApp: App {
    @AppStorage("appearanceMode") private var appearanceMode = "dark"

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(appearanceMode == "system" ? nil : .dark)
                .tint(Theme.emerald)
        }
    }
}
