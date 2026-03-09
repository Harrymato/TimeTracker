import SwiftUI

@main
struct TimeTrackerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            PopoverContentView()
                .environmentObject(appDelegate.authService)
                .environmentObject(appDelegate.trackingVM)
        } label: {
            MenuBarLabel()
                .environmentObject(appDelegate.trackingVM)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    @EnvironmentObject var trackingVM: TimeTrackingViewModel

    var body: some View {
        switch trackingVM.appState {
        case .tracking:
            Label("Time Tracker", systemImage: "clock.fill")
        case .inactive:
            Label("Time Tracker", systemImage: "clock.badge.exclamationmark")
        default:
            Label("Time Tracker", systemImage: "clock")
        }
    }
}
