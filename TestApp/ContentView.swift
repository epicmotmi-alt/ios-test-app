import SwiftUI

struct ContentView: View {
    @StateObject private var vaultStore = VaultStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            VaultView(store: vaultStore)
                .tabItem {
                    Label("الخزنة", systemImage: "lock.shield.fill")
                }
                .tag(0)

            PasswordLabView()
                .tabItem {
                    Label("كلمات المرور", systemImage: "key.fill")
                }
                .tag(1)

            ToolsView()
                .tabItem {
                    Label("الأدوات", systemImage: "wrench.and.screwdriver.fill")
                }
                .tag(2)

            QRChecklistView()
                .tabItem {
                    Label("QR والحماية", systemImage: "qrcode.viewfinder")
                }
                .tag(3)
        }
        .toolbarBackground(Theme.card, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .onChange(of: scenePhase) { phase in
            // Auto-lock only on background: the Face ID prompt itself makes
            // the scene inactive, and locking then would loop forever.
            if phase == .background {
                vaultStore.lock()
            }
        }
    }
}
