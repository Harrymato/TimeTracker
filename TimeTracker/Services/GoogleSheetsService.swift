import Foundation

@MainActor
final class GoogleSheetsService: ObservableObject {
    private let authService: GoogleAuthService

    init(authService: GoogleAuthService) {
        self.authService = authService
    }

    // MARK: - List Spreadsheets (via Drive API)

    func listSpreadsheets() async throws -> [Spreadsheet] {
        let accessToken = try await authService.getValidAccessToken()

        var components = URLComponents(string: Constants.driveFilesURL)!
        components.queryItems = [
            URLQueryItem(name: "q", value: "mimeType='application/vnd.google-apps.spreadsheet' and trashed=false"),
            URLQueryItem(name: "fields", value: "files(id,name)"),
            URLQueryItem(name: "orderBy", value: "modifiedTime desc"),
            URLQueryItem(name: "pageSize", value: "50")
        ]

        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let files = json?["files"] as? [[String: Any]] ?? []

        return files.compactMap { file in
            guard let id = file["id"] as? String,
                  let name = file["name"] as? String else { return nil }
            return Spreadsheet(id: id, name: name)
        }
    }

    // MARK: - List Tabs (Sheets within a Spreadsheet)

    func listTabs(spreadsheetId: String) async throws -> [Spreadsheet.Tab] {
        let accessToken = try await authService.getValidAccessToken()

        let url = URL(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId)?fields=sheets.properties")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let sheets = json?["sheets"] as? [[String: Any]] ?? []

        return sheets.compactMap { sheet in
            guard let props = sheet["properties"] as? [String: Any],
                  let sheetId = props["sheetId"] as? Int,
                  let title = props["title"] as? String else { return nil }
            return Spreadsheet.Tab(id: sheetId, name: title)
        }
    }

    // MARK: - Append Row

    /// Appends a new row and returns the 1-based row number of the appended row.
    func appendRow(spreadsheetId: String, tab: String, values: [String]) async throws -> Int {
        let accessToken = try await authService.getValidAccessToken()

        let encodedTab = tab.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tab
        var components = URLComponents(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId)/values/\(encodedTab)!A:D:append")!
        components.queryItems = [
            URLQueryItem(name: "valueInputOption", value: "USER_ENTERED"),
            URLQueryItem(name: "insertDataOption", value: "INSERT_ROWS"),
            URLQueryItem(name: "includeValuesInResponse", value: "false")
        ]

        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = ["values": [values]]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)

        // Parse the updated range to get row number
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let updates = json?["updates"] as? [String: Any]
        let updatedRange = updates?["updatedRange"] as? String ?? ""

        // Extract row number from range like "Sheet1!A5:D5"
        let rowNumber = extractRowNumber(from: updatedRange)
        return rowNumber
    }

    // MARK: - Update Row

    func updateRow(spreadsheetId: String, tab: String, row: Int, values: [String]) async throws {
        let accessToken = try await authService.getValidAccessToken()

        let encodedTab = tab.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tab
        let range = "\(encodedTab)!A\(row):D\(row)"
        let encodedRange = range.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? range

        var components = URLComponents(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId)/values/\(encodedRange)")!
        components.queryItems = [
            URLQueryItem(name: "valueInputOption", value: "USER_ENTERED")
        ]

        var request = URLRequest(url: components.url!)
        request.httpMethod = "PUT"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = ["values": [values]]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)
    }

    // MARK: - Close Open Entry

    /// Checks the last data row. If its End Time (column C) is empty, fills it with the current time.
    func closeLastOpenEntry(spreadsheetId: String, tab: String) async throws {
        let accessToken = try await authService.getValidAccessToken()

        // Fetch all values to find the last row with data
        let encodedTab = tab.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tab
        let url = URL(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId)/values/\(encodedTab)!A:D")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let allRows = json?["values"] as? [[String]] ?? []

        guard !allRows.isEmpty else { return }

        // Find the last row (1-based index in the sheet)
        let lastRowIndex = allRows.count // 1-based row number
        let lastRow = allRows[lastRowIndex - 1]

        // Skip if it's the header row
        if lastRow.first == Constants.sheetHeaders[0] { return }

        // Check if End Time (column C, index 2) is empty
        let endTime = lastRow.count > 2 ? lastRow[2] : ""
        guard endTime.trimmingCharacters(in: .whitespaces).isEmpty else { return }

        // End time is missing — fill it with current time
        let nowTimeString = DateFormatting.timeString(from: Date())
        var updatedRow = lastRow
        while updatedRow.count < 4 {
            updatedRow.append("")
        }
        updatedRow[2] = nowTimeString

        try await updateRow(
            spreadsheetId: spreadsheetId,
            tab: tab,
            row: lastRowIndex,
            values: updatedRow
        )
    }

    // MARK: - Ensure Headers

    /// Checks if row 1 has headers; if not, inserts them.
    func ensureHeaders(spreadsheetId: String, tab: String) async throws {
        let accessToken = try await authService.getValidAccessToken()

        let encodedTab = tab.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tab
        let url = URL(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId)/values/\(encodedTab)!A1:D1")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let values = json?["values"] as? [[String]] ?? []

        // Check if first row already has our headers
        if let firstRow = values.first,
           firstRow.count >= 4,
           firstRow[0] == Constants.sheetHeaders[0] {
            return // Headers already exist
        }

        // No headers — write them
        let headerURL = URL(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId)/values/\(encodedTab)!A1:D1?valueInputOption=USER_ENTERED")!
        var writeRequest = URLRequest(url: headerURL)
        writeRequest.httpMethod = "PUT"
        writeRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        writeRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // If sheet is empty, just write headers. If it has data without headers, insert a row first.
        if values.isEmpty {
            let body: [String: Any] = ["values": [Constants.sheetHeaders]]
            writeRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (writeData, writeResponse) = try await URLSession.shared.data(for: writeRequest)
            try validateResponse(writeResponse, data: writeData)
        } else {
            // Sheet has data but no headers — insert a row at the top
            try await insertRowAtTop(spreadsheetId: spreadsheetId, tab: tab, values: Constants.sheetHeaders)
        }
    }

    private func insertRowAtTop(spreadsheetId: String, tab: String, values: [String]) async throws {
        let accessToken = try await authService.getValidAccessToken()

        // First get the sheetId for the tab
        let tabs = try await listTabs(spreadsheetId: spreadsheetId)
        guard let sheetId = tabs.first(where: { $0.name == tab })?.id else { return }

        // Insert an empty row at position 0
        let insertURL = URL(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId):batchUpdate")!
        var insertRequest = URLRequest(url: insertURL)
        insertRequest.httpMethod = "POST"
        insertRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        insertRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let insertBody: [String: Any] = [
            "requests": [[
                "insertDimension": [
                    "range": [
                        "sheetId": sheetId,
                        "dimension": "ROWS",
                        "startIndex": 0,
                        "endIndex": 1
                    ],
                    "inheritFromBefore": false
                ]
            ]]
        ]
        insertRequest.httpBody = try JSONSerialization.data(withJSONObject: insertBody)
        let (insertData, insertResponse) = try await URLSession.shared.data(for: insertRequest)
        try validateResponse(insertResponse, data: insertData)

        // Now write headers to row 1
        let encodedTab = tab.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tab
        let headerURL = URL(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId)/values/\(encodedTab)!A1:D1?valueInputOption=USER_ENTERED")!
        var writeRequest = URLRequest(url: headerURL)
        writeRequest.httpMethod = "PUT"
        writeRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        writeRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = ["values": [values]]
        writeRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (writeData, writeResponse) = try await URLSession.shared.data(for: writeRequest)
        try validateResponse(writeResponse, data: writeData)
    }

    // MARK: - Fetch All Rows (for metrics)

    /// Returns all data rows (excluding the header row).
    func fetchAllRows(spreadsheetId: String, tab: String) async throws -> [[String]] {
        let accessToken = try await authService.getValidAccessToken()

        let encodedTab = tab.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tab
        let url = URL(string: "\(Constants.sheetsBaseURL)/\(spreadsheetId)/values/\(encodedTab)!A:D")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let allRows = json?["values"] as? [[String]] ?? []

        // Skip header row if present
        if let first = allRows.first,
           first.first == Constants.sheetHeaders[0] {
            return Array(allRows.dropFirst())
        }
        return allRows
    }

    // MARK: - Helpers

    private func validateResponse(_ response: URLResponse, data: Data) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SheetsError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "unknown"
            throw SheetsError.apiError(statusCode: httpResponse.statusCode, message: body)
        }
    }

    private func extractRowNumber(from range: String) -> Int {
        // Range format: "'Sheet Name'!A5:D5" or "Sheet1!A5:D5"
        guard let exclamation = range.lastIndex(of: "!") else { return 1 }
        let cellRange = String(range[range.index(after: exclamation)...])
        // Extract numbers from something like "A5:D5"
        let digits = cellRange.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
        // Take first number
        let scanner = Scanner(string: cellRange)
        scanner.charactersToBeSkipped = CharacterSet.letters
        var row = 0
        if scanner.scanInt(&row) {
            return row
        }
        return Int(digits.prefix(while: { $0.isNumber })) ?? 1
    }
}

enum SheetsError: LocalizedError {
    case invalidResponse
    case apiError(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from Google Sheets"
        case .apiError(let statusCode, let message):
            return "Sheets API error (\(statusCode)): \(message)"
        }
    }
}
