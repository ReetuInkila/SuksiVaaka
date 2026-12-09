import SwiftUI

@main
struct SuksiVaakaApp: App {
    @State private var scale = ScaleManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(scale)
        }
    }
}
