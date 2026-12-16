import SwiftUI

@main
struct iHikeApp: App {
    @State private var store = RouteStore()
    @State private var tracker = LocationTracker()

    var body: some Scene {
        WindowGroup {
            RouteListView()
                .environment(store)
                .environment(tracker)
        }
    }
}
