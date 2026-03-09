import Cocoa
import SwiftUI
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let authService = GoogleAuthService()
    lazy var sheetsService = GoogleSheetsService(authService: authService)
    lazy var trackingVM = TimeTrackingViewModel(authService: authService, sheetsService: sheetsService)

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Register as login item so it auto-starts on boot
        enableLoginItem()

        // If we have a token, refresh it and auto-start tracking
        if authService.currentToken != nil {
            Task {
                try? await authService.refreshAccessToken()
                await authService.fetchUserEmail()

                // Auto-start tracking if sheet is configured and we're authenticated
                if authService.isAuthenticated && trackingVM.hasSheetSelected {
                    await trackingVM.startTracking()
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if trackingVM.appState == .tracking || trackingVM.appState == .inactive {
            Task {
                await trackingVM.stopTracking()
            }
        }
    }

    private func enableLoginItem() {
        if #available(macOS 13.0, *) {
            try? SMAppService.mainApp.register()
        }
    }
}
