import SwiftUI

struct PopoverContentView: View {
    @EnvironmentObject var authService: GoogleAuthService
    @EnvironmentObject var trackingVM: TimeTrackingViewModel

    var body: some View {
        Group {
            if !authService.isAuthenticated {
                LoginView()
            } else if !trackingVM.hasSheetSelected {
                SheetPickerView(sheetsService: GoogleSheetsService(authService: authService))
            } else {
                TrackingView()
            }
        }
        .environmentObject(authService)
        .environmentObject(trackingVM)
    }
}
