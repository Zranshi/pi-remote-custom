import SwiftUI

@main
struct PiRemoteNativeApp: App {
    @StateObject private var store = RelayChatStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}
