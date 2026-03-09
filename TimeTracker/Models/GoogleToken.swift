import Foundation

struct GoogleToken: Codable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: Int
    let tokenType: String
    let scope: String?
    var expirationDate: Date

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case tokenType = "token_type"
        case scope
        case expirationDate
    }

    var isExpired: Bool {
        Date() >= expirationDate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accessToken = try container.decode(String.self, forKey: .accessToken)
        refreshToken = try container.decodeIfPresent(String.self, forKey: .refreshToken)
        expiresIn = try container.decodeIfPresent(Int.self, forKey: .expiresIn) ?? 3600
        tokenType = try container.decodeIfPresent(String.self, forKey: .tokenType) ?? "Bearer"
        scope = try container.decodeIfPresent(String.self, forKey: .scope)
        expirationDate = try container.decodeIfPresent(Date.self, forKey: .expirationDate)
            ?? Date().addingTimeInterval(TimeInterval(expiresIn))
    }

    init(accessToken: String, refreshToken: String?, expiresIn: Int, tokenType: String = "Bearer", scope: String? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
        self.tokenType = tokenType
        self.scope = scope
        self.expirationDate = Date().addingTimeInterval(TimeInterval(expiresIn))
    }
}
