import Foundation

struct Spreadsheet: Identifiable, Codable, Hashable {
    let id: String
    let name: String

    struct Tab: Identifiable, Codable, Hashable {
        let id: Int
        let name: String
    }
}
