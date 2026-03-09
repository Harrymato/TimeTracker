import Foundation

@MainActor
final class SheetPickerViewModel: ObservableObject {
    @Published var spreadsheets: [Spreadsheet] = []
    @Published var tabs: [Spreadsheet.Tab] = []
    @Published var isLoadingSheets = false
    @Published var isLoadingTabs = false
    @Published var errorMessage: String?

    private let sheetsService: GoogleSheetsService

    init(sheetsService: GoogleSheetsService) {
        self.sheetsService = sheetsService
    }

    func loadSpreadsheets() async {
        isLoadingSheets = true
        errorMessage = nil

        do {
            spreadsheets = try await sheetsService.listSpreadsheets()
        } catch {
            errorMessage = "Failed to load spreadsheets: \(error.localizedDescription)"
        }

        isLoadingSheets = false
    }

    func loadTabs(for spreadsheet: Spreadsheet) async {
        isLoadingTabs = true
        errorMessage = nil
        tabs = []

        do {
            tabs = try await sheetsService.listTabs(spreadsheetId: spreadsheet.id)
        } catch {
            errorMessage = "Failed to load tabs: \(error.localizedDescription)"
        }

        isLoadingTabs = false
    }
}
