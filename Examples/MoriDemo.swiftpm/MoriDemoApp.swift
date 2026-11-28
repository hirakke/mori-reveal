import SwiftUI

@main
struct MoriDemoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.locale, Locale(identifier: "ja"))
        }
    }
}
