import Foundation
import Combine
import SwiftUI

@MainActor
final class TimeTrackingViewModel: ObservableObject {
    @Published var appState: AppState = .idle
    @Published var currentEntry: TimeEntry?
    @Published var taskDescription: String = "" {
        didSet {
            UserDefaults.standard.set(taskDescription, forKey: Constants.lastDescription)
        }
    }
    @Published var elapsedTime: TimeInterval = 0
    @Published var errorMessage: String?
    @Published var savedActions: [String] = []

    private let sheetsService: GoogleSheetsService
    private let authService: GoogleAuthService
    let activityMonitor = ActivityMonitorService()
    private(set) lazy var metricsVM = MetricsViewModel(sheetsService: sheetsService)

    private var displayTimer: AnyCancellable?
    private var activityCancellable: AnyCancellable?
    private var descriptionCancellable: AnyCancellable?

    // Selected sheet info
    @AppStorage(Constants.selectedSpreadsheetID) var spreadsheetId: String = ""
    @AppStorage(Constants.selectedSpreadsheetName) var spreadsheetName: String = ""
    @AppStorage(Constants.selectedTabName) var tabName: String = ""
    @AppStorage(Constants.selectedTabID) var tabId: Int = 0

    var hasSheetSelected: Bool {
        !spreadsheetId.isEmpty && !tabName.isEmpty
    }

    init(authService: GoogleAuthService, sheetsService: GoogleSheetsService) {
        self.authService = authService
        self.sheetsService = sheetsService
        self.taskDescription = UserDefaults.standard.string(forKey: Constants.lastDescription) ?? ""
        loadSavedActions()
        setupActivityObserver()
        setupDescriptionDebounce()
    }

    // MARK: - Saved Actions

    private func loadSavedActions() {
        savedActions = UserDefaults.standard.stringArray(forKey: Constants.savedActions) ?? []
    }

    func addSavedAction(_ action: String) {
        let trimmed = action.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !savedActions.contains(trimmed) else { return }
        savedActions.append(trimmed)
        savedActions.sort()
        UserDefaults.standard.set(savedActions, forKey: Constants.savedActions)
    }

    func removeSavedAction(_ action: String) {
        savedActions.removeAll { $0 == action }
        UserDefaults.standard.set(savedActions, forKey: Constants.savedActions)
    }

    // MARK: - Setup

    private func setupActivityObserver() {
        activityCancellable = activityMonitor.$isInactive
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isInactive in
                guard let self = self else { return }
                if isInactive && self.appState == .tracking {
                    Task { await self.onInactivityDetected() }
                } else if !isInactive && self.appState == .inactive {
                    Task { await self.onActivityResumed() }
                }
            }
    }

    private func setupDescriptionDebounce() {
        descriptionCancellable = $taskDescription
            .removeDuplicates()
            .debounce(for: .milliseconds(800), scheduler: DispatchQueue.main)
            .sink { [weak self] newDescription in
                guard let self = self, self.appState == .tracking else { return }
                Task { await self.onDescriptionChanged(newDescription) }
            }
    }

    // MARK: - Start Tracking

    func startTracking() async {
        guard hasSheetSelected else {
            errorMessage = "Please select a spreadsheet and tab first."
            return
        }

        errorMessage = nil

        // Ensure headers exist in the sheet
        do {
            try await sheetsService.ensureHeaders(spreadsheetId: spreadsheetId, tab: tabName)
        } catch {
            // Non-fatal — continue even if header check fails
        }

        // Close any previous entry that has no end time (e.g. app crashed or was force-quit)
        do {
            try await sheetsService.closeLastOpenEntry(spreadsheetId: spreadsheetId, tab: tabName)
        } catch {
            // Non-fatal
        }

        let entry = TimeEntry(startTime: Date(), description: taskDescription)
        currentEntry = entry

        // Save action for reuse if not empty
        if !taskDescription.isEmpty {
            addSavedAction(taskDescription)
        }

        // Write to Google Sheets
        do {
            let values = DateFormatting.sheetValues(
                start: entry.startTime,
                end: nil,
                description: entry.description
            )
            let row = try await sheetsService.appendRow(
                spreadsheetId: spreadsheetId,
                tab: tabName,
                values: values
            )
            currentEntry?.rowIndex = row
        } catch {
            errorMessage = "Failed to write to sheet: \(error.localizedDescription)"
            // Continue tracking locally even if sheet write fails
        }

        appState = .tracking
        activityMonitor.start()
        startDisplayTimer()
    }

    // MARK: - Stop Tracking

    func stopTracking() async {
        guard var entry = currentEntry else { return }

        entry.endTime = Date()
        currentEntry = entry

        // Update end time in Google Sheets
        if let row = entry.rowIndex {
            do {
                let values = DateFormatting.sheetValues(
                    start: entry.startTime,
                    end: entry.endTime,
                    description: entry.description
                )
                try await sheetsService.updateRow(
                    spreadsheetId: spreadsheetId,
                    tab: tabName,
                    row: row,
                    values: values
                )
            } catch {
                errorMessage = "Failed to update sheet: \(error.localizedDescription)"
            }
        }

        stopDisplayTimer()
        activityMonitor.stop()
        appState = .idle
        currentEntry = nil
        elapsedTime = 0

        // Refresh metrics after stopping
        await metricsVM.loadMetrics(spreadsheetId: spreadsheetId, tab: tabName)
    }

    // MARK: - Description Changed

    private func onDescriptionChanged(_ newDescription: String) async {
        guard var entry = currentEntry, appState == .tracking else { return }
        guard newDescription != entry.description else { return }

        let now = Date()

        if DateFormatting.isSameMinute(entry.startTime, now) {
            // Same minute: update existing row
            entry.description = newDescription
            currentEntry = entry

            if let row = entry.rowIndex {
                do {
                    let values = DateFormatting.sheetValues(
                        start: entry.startTime,
                        end: nil,
                        description: newDescription
                    )
                    try await sheetsService.updateRow(
                        spreadsheetId: spreadsheetId,
                        tab: tabName,
                        row: row,
                        values: values
                    )
                } catch {
                    errorMessage = "Failed to update description: \(error.localizedDescription)"
                }
            }
        } else {
            // Different minute: close current entry and start new one
            entry.endTime = now
            if let row = entry.rowIndex {
                do {
                    let values = DateFormatting.sheetValues(
                        start: entry.startTime,
                        end: now,
                        description: entry.description
                    )
                    try await sheetsService.updateRow(
                        spreadsheetId: spreadsheetId,
                        tab: tabName,
                        row: row,
                        values: values
                    )
                } catch {
                    errorMessage = "Failed to update sheet: \(error.localizedDescription)"
                }
            }

            // Save new action for reuse
            if !newDescription.isEmpty {
                addSavedAction(newDescription)
            }

            // Start new entry
            let newEntry = TimeEntry(startTime: now, description: newDescription)
            currentEntry = newEntry

            do {
                let values = DateFormatting.sheetValues(
                    start: now,
                    end: nil,
                    description: newDescription
                )
                let row = try await sheetsService.appendRow(
                    spreadsheetId: spreadsheetId,
                    tab: tabName,
                    values: values
                )
                currentEntry?.rowIndex = row
            } catch {
                errorMessage = "Failed to write new entry: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Inactivity

    private func onInactivityDetected() async {
        guard var entry = currentEntry else { return }

        // Set end time to when activity actually stopped
        let endTime = activityMonitor.lastActivityDate
        entry.endTime = endTime
        currentEntry = entry

        if let row = entry.rowIndex {
            do {
                let values = DateFormatting.sheetValues(
                    start: entry.startTime,
                    end: endTime,
                    description: entry.description
                )
                try await sheetsService.updateRow(
                    spreadsheetId: spreadsheetId,
                    tab: tabName,
                    row: row,
                    values: values
                )
            } catch {
                errorMessage = "Failed to update sheet: \(error.localizedDescription)"
            }
        }

        stopDisplayTimer()
        appState = .inactive
    }

    private func onActivityResumed() async {
        guard appState == .inactive else { return }

        let description = currentEntry?.description ?? taskDescription

        // Start a new entry
        let newEntry = TimeEntry(startTime: Date(), description: description)
        currentEntry = newEntry

        do {
            let values = DateFormatting.sheetValues(
                start: newEntry.startTime,
                end: nil,
                description: description
            )
            let row = try await sheetsService.appendRow(
                spreadsheetId: spreadsheetId,
                tab: tabName,
                values: values
            )
            currentEntry?.rowIndex = row
        } catch {
            errorMessage = "Failed to write new entry: \(error.localizedDescription)"
        }

        appState = .tracking
        startDisplayTimer()
    }

    // MARK: - Display Timer

    private func startDisplayTimer() {
        displayTimer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self = self, let entry = self.currentEntry else { return }
                self.elapsedTime = Date().timeIntervalSince(entry.startTime)
            }
    }

    private func stopDisplayTimer() {
        displayTimer?.cancel()
        displayTimer = nil
    }
}
