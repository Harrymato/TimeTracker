import Foundation

struct TimeEntry: Identifiable, Equatable {
    let id: UUID
    var startTime: Date
    var endTime: Date?
    var description: String
    var rowIndex: Int? // Google Sheets row number (1-based)

    init(startTime: Date = Date(), description: String = "", rowIndex: Int? = nil) {
        self.id = UUID()
        self.startTime = startTime
        self.endTime = nil
        self.description = description
        self.rowIndex = rowIndex
    }
}
