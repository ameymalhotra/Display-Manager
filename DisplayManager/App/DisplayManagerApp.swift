import SwiftUI

@main
struct DisplayManagerApp: App {
    @StateObject private var service = BrightnessSyncService()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(service: service)
                .onAppear {
                    service.refreshAccessibilityStatus()
                }
        } label: {
            Image("MenuBarIcon")
                .renderingMode(.original)
        }
        .menuBarExtraStyle(.window)
    }
}
