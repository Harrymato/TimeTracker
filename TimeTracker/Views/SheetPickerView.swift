import SwiftUI

struct SheetPickerView: View {
    @EnvironmentObject var trackingVM: TimeTrackingViewModel
    @StateObject private var pickerVM: SheetPickerViewModel
    @State private var selectedSpreadsheet: Spreadsheet?
    @State private var selectedTab: Spreadsheet.Tab?
    @State private var searchText = ""

    init(sheetsService: GoogleSheetsService) {
        _pickerVM = StateObject(wrappedValue: SheetPickerViewModel(sheetsService: sheetsService))
    }

    var filteredSpreadsheets: [Spreadsheet] {
        if searchText.isEmpty {
            return pickerVM.spreadsheets
        }
        return pickerVM.spreadsheets.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Select Spreadsheet")
                .font(.headline)

            if pickerVM.isLoadingSheets {
                ProgressView("Loading spreadsheets...")
                    .frame(maxWidth: .infinity)
            } else if pickerVM.spreadsheets.isEmpty {
                VStack(spacing: 8) {
                    Text("No spreadsheets found")
                        .foregroundColor(.secondary)
                    Button("Retry") {
                        Task { await pickerVM.loadSpreadsheets() }
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                TextField("Search...", text: $searchText)
                    .textFieldStyle(.roundedBorder)

                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(filteredSpreadsheets) { sheet in
                            Button(action: { selectSpreadsheet(sheet) }) {
                                HStack {
                                    Image(systemName: "tablecells")
                                        .foregroundColor(.green)
                                    Text(sheet.name)
                                        .lineLimit(1)
                                    Spacer()
                                    if selectedSpreadsheet?.id == sheet.id {
                                        Image(systemName: "checkmark")
                                            .foregroundColor(.accentColor)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(selectedSpreadsheet?.id == sheet.id
                                          ? Color.accentColor.opacity(0.1)
                                          : Color.clear)
                            )
                        }
                    }
                }
                .frame(maxHeight: 200)
            }

            // Tab selection
            if selectedSpreadsheet != nil {
                Divider()

                if pickerVM.isLoadingTabs {
                    ProgressView("Loading tabs...")
                } else if !pickerVM.tabs.isEmpty {
                    Text("Select Tab")
                        .font(.subheadline)
                        .fontWeight(.medium)

                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(pickerVM.tabs) { tab in
                                Button(action: { selectedTab = tab }) {
                                    HStack {
                                        Text(tab.name)
                                        Spacer()
                                        if selectedTab?.id == tab.id {
                                            Image(systemName: "checkmark")
                                                .foregroundColor(.accentColor)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(selectedTab?.id == tab.id
                                              ? Color.accentColor.opacity(0.1)
                                              : Color.clear)
                                )
                            }
                        }
                    }
                    .frame(maxHeight: 120)
                }
            }

            // Confirm button
            if selectedTab != nil {
                Button("Confirm Selection") {
                    confirmSelection()
                }
                .buttonStyle(.borderedProminent)
            }

            if let error = pickerVM.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
        .padding(20)
        .frame(width: 300)
        .task {
            await pickerVM.loadSpreadsheets()
        }
    }

    private func selectSpreadsheet(_ sheet: Spreadsheet) {
        selectedSpreadsheet = sheet
        selectedTab = nil
        Task { await pickerVM.loadTabs(for: sheet) }
    }

    private func confirmSelection() {
        guard let sheet = selectedSpreadsheet, let tab = selectedTab else { return }
        trackingVM.spreadsheetId = sheet.id
        trackingVM.spreadsheetName = sheet.name
        trackingVM.tabName = tab.name
        trackingVM.tabId = tab.id
    }
}
