import SwiftUI

@main
struct SalmonOutlookApp: App {
    @State private var store = OutlookStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
        }
    }
}
