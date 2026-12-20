import SwiftUI

@main
struct ZooCasinoApp: App {
    @State private var store = CasinoStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    store.handleIncomingURL(url)
                }
        }
    }
}
