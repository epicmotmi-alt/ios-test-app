import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            LensSearchView()
                .tabItem {
                    Label("بحث بالكاميرا", systemImage: "camera.viewfinder")
                }
                .tag(0)

            SavedView()
                .tabItem {
                    Label("المحفوظات", systemImage: "heart.fill")
                }
                .tag(1)

            HistorySettingsView()
                .tabItem {
                    Label("السجل والإعدادات", systemImage: "clock.arrow.circlepath")
                }
                .tag(2)
        }
        .tint(Theme.pink)
    }
}
