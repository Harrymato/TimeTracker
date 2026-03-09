import Foundation

enum DateFormatting {
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    private static let elapsedFormatter: DateComponentsFormatter = {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.hour, .minute, .second]
        f.zeroFormattingBehavior = .pad
        return f
    }()

    static func dateString(from date: Date) -> String {
        dateFormatter.string(from: date)
    }

    static func timeString(from date: Date) -> String {
        timeFormatter.string(from: date)
    }

    static func elapsedString(from interval: TimeInterval) -> String {
        elapsedFormatter.string(from: interval) ?? "00:00:00"
    }

    static func sheetValues(start: Date, end: Date?, description: String) -> [String] {
        var values = [
            dateString(from: start),
            timeString(from: start)
        ]
        if let end = end {
            values.append(timeString(from: end))
        } else {
            values.append("")
        }
        values.append(description)
        return values
    }

    static func isSameMinute(_ date1: Date, _ date2: Date) -> Bool {
        let cal = Calendar.current
        let c1 = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date1)
        let c2 = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date2)
        return c1 == c2
    }
}
