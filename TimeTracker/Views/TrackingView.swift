import SwiftUI

struct TrackingView: View {
    @EnvironmentObject var trackingVM: TimeTrackingViewModel
    @EnvironmentObject var authService: GoogleAuthService

    @State private var showingSheetPicker = false
    @State private var showingMetrics = false
    @State private var showingManageActions = false

    var body: some View {
        VStack(spacing: 14) {
            // Header
            HStack {
                if let email = authService.userEmail {
                    Text(email)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Menu {
                    Button("Change Sheet...") { showingSheetPicker = true }
                    Button("Manage Actions...") { showingManageActions = true }
                    Divider()
                    Button("Sign Out") { signOut() }
                    Divider()
                    Button("Quit") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "gear")
                        .font(.system(size: 14))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 24)
            }

            // Sheet info
            HStack(spacing: 4) {
                Image(systemName: "tablecells")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("\(trackingVM.spreadsheetName) / \(trackingVM.tabName)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Divider()

            // Timer display
            Text(DateFormatting.elapsedString(from: trackingVM.elapsedTime))
                .font(.system(size: 36, weight: .light, design: .monospaced))
                .foregroundColor(timerColor)

            // Status
            Text(statusText)
                .font(.caption)
                .foregroundColor(statusColor)

            // Description: dropdown + freeform combo
            ActionPicker(
                text: $trackingVM.taskDescription,
                savedActions: trackingVM.savedActions
            )

            // Start/Stop button
            Button(action: toggleTracking) {
                HStack(spacing: 8) {
                    Image(systemName: buttonIcon)
                    Text(buttonText)
                        .fontWeight(.medium)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(buttonColor)

            // Error message
            if let error = trackingVM.errorMessage {
                Text(error)
                    .font(.caption2)
                    .foregroundColor(.red)
                    .lineLimit(2)
            }

            // Metrics toggle
            Divider()

            DisclosureGroup(isExpanded: $showingMetrics) {
                MetricsView(
                    metricsVM: trackingVM.metricsVM,
                    spreadsheetId: trackingVM.spreadsheetId,
                    tabName: trackingVM.tabName
                )
                .padding(.top, 8)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chart.bar.fill")
                        .font(.caption)
                    Text("Hours Summary")
                        .font(.caption)
                        .fontWeight(.medium)
                }
            }
        }
        .padding(20)
        .frame(width: 320)
        .sheet(isPresented: $showingSheetPicker) {
            SheetPickerView(sheetsService: GoogleSheetsService(authService: authService))
                .environmentObject(trackingVM)
        }
        .sheet(isPresented: $showingManageActions) {
            ManageActionsView()
                .environmentObject(trackingVM)
        }
    }

    // MARK: - Computed Properties

    private var statusText: String {
        switch trackingVM.appState {
        case .tracking: return "Tracking"
        case .inactive: return "Inactive — will resume on activity"
        case .idle: return "Ready"
        case .unauthorized: return "Please sign in"
        }
    }

    private var statusColor: Color {
        switch trackingVM.appState {
        case .tracking: return .green
        case .inactive: return .orange
        case .idle: return .secondary
        case .unauthorized: return .red
        }
    }

    private var timerColor: Color {
        switch trackingVM.appState {
        case .tracking: return .primary
        case .inactive: return .orange
        default: return .secondary
        }
    }

    private var buttonText: String {
        switch trackingVM.appState {
        case .tracking, .inactive: return "Stop"
        default: return "Start"
        }
    }

    private var buttonIcon: String {
        switch trackingVM.appState {
        case .tracking, .inactive: return "stop.fill"
        default: return "play.fill"
        }
    }

    private var buttonColor: Color {
        switch trackingVM.appState {
        case .tracking, .inactive: return .red
        default: return .green
        }
    }

    // MARK: - Actions

    private func toggleTracking() {
        Task {
            if trackingVM.appState == .tracking || trackingVM.appState == .inactive {
                await trackingVM.stopTracking()
            } else {
                await trackingVM.startTracking()
            }
        }
    }

    private func signOut() {
        Task {
            if trackingVM.appState == .tracking {
                await trackingVM.stopTracking()
            }
        }
        trackingVM.spreadsheetId = ""
        trackingVM.spreadsheetName = ""
        trackingVM.tabName = ""
        trackingVM.tabId = 0
        authService.signOut()
    }
}

// MARK: - Action Picker (dropdown + freeform text)

struct ActionPicker: View {
    @Binding var text: String
    let savedActions: [String]

    var body: some View {
        HStack(spacing: 4) {
            TextField("What are you working on?", text: $text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13))

            if !savedActions.isEmpty {
                Menu {
                    ForEach(savedActions, id: \.self) { action in
                        Button(action) {
                            text = action
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.accentColor)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 24)
            }
        }
    }
}

// MARK: - Manage Saved Actions

struct ManageActionsView: View {
    @EnvironmentObject var trackingVM: TimeTrackingViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var newAction = ""

    var body: some View {
        VStack(spacing: 16) {
            Text("Saved Actions")
                .font(.headline)

            // Add new action
            HStack {
                TextField("New action...", text: $newAction)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addAction() }
                Button(action: addAction) {
                    Image(systemName: "plus.circle.fill")
                }
                .buttonStyle(.borderless)
                .disabled(newAction.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            // List existing actions
            if trackingVM.savedActions.isEmpty {
                Text("No saved actions yet.\nActions are saved automatically when you use them.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
            } else {
                List {
                    ForEach(trackingVM.savedActions, id: \.self) { action in
                        HStack {
                            Text(action)
                                .font(.system(size: 13))
                            Spacer()
                            Button {
                                trackingVM.removeSavedAction(action)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .frame(maxHeight: 200)
            }

            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
        .padding(20)
        .frame(width: 300, height: 350)
    }

    private func addAction() {
        trackingVM.addSavedAction(newAction)
        newAction = ""
    }
}
