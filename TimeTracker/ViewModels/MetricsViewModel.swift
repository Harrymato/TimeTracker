import Foundation

@MainActor
final class MetricsViewModel: ObservableObject {
    @Published var todayHours: Double = 0
    @Published var weekHours: Double = 0
    @Published var monthHours: Double = 0
    @Published var allTimeHours: Double = 0
    @Published var totalDaysWorked: Int = 0
    @Published var dailyAverage: Double = 0
    @Published var weeklyAverage: Double = 0
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let sheetsService: GoogleSheetsService

    init(sheetsService: GoogleSheetsService) {
        self.sheetsService = sheetsService
    }

    func loadMetrics(spreadsheetId: String, tab: String) async {
        isLoading = true
        errorMessage = nil

        do {
            let rows = try await sheetsService.fetchAllRows(spreadsheetId: spreadsheetId, tab: tab)
            calculateMetrics(from: rows)
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    private func calculateMetrics(from rows: [[String]]) {
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)
        let weekStart = cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? todayStart
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? todayStart

        var todayTotal: TimeInterval = 0
        var weekTotal: TimeInterval = 0
        var monthTotal: TimeInterval = 0
        var allTimeTotal: TimeInterval = 0
        var uniqueDays = Set<String>()

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"

        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "h:mm a"

        // Also try 24-hour format as fallback
        let timeFormatter24 = DateFormatter()
        timeFormatter24.dateFormat = "HH:mm"

        for row in rows {
            guard row.count >= 3,
                  !row[0].isEmpty,
                  !row[1].isEmpty,
                  !row[2].isEmpty else { continue }

            guard let date = dateFormatter.date(from: row[0]) else { continue }

            let startTime = timeFormatter.date(from: row[1]) ?? timeFormatter24.date(from: row[1])
            let endTime = timeFormatter.date(from: row[2]) ?? timeFormatter24.date(from: row[2])

            guard let start = startTime, let end = endTime else { continue }

            let duration = end.timeIntervalSince(start)
            guard duration > 0 else { continue }

            let dayStart = cal.startOfDay(for: date)
            uniqueDays.insert(row[0])
            allTimeTotal += duration

            if dayStart >= todayStart {
                todayTotal += duration
            }
            if dayStart >= weekStart {
                weekTotal += duration
            }
            if dayStart >= monthStart {
                monthTotal += duration
            }
        }

        todayHours = todayTotal / 3600.0
        weekHours = weekTotal / 3600.0
        monthHours = monthTotal / 3600.0
        allTimeHours = allTimeTotal / 3600.0
        totalDaysWorked = uniqueDays.count

        dailyAverage = totalDaysWorked > 0 ? allTimeHours / Double(totalDaysWorked) : 0

        // Weekly average: total hours / number of distinct weeks
        let distinctWeeks = Set(uniqueDays.compactMap { dateString -> String? in
            guard let date = dateFormatter.date(from: dateString) else { return nil }
            let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
            return "\(comps.yearForWeekOfYear ?? 0)-W\(comps.weekOfYear ?? 0)"
        })
        weeklyAverage = distinctWeeks.count > 0 ? allTimeHours / Double(distinctWeeks.count) : 0
    }
}
