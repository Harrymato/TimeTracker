import Foundation

enum Constants {
    // OAuth
    static let googleClientID = "457004106804-gkrc5jojoffuu3g0p18osc4dk487vgb7.apps.googleusercontent.com"
    static let redirectURI = "com.storeconnect.timetracker:/callback"
    static let oauthCallbackScheme = "com.storeconnect.timetracker"

    static let oauthScopes = [
        "https://www.googleapis.com/auth/spreadsheets",
        "https://www.googleapis.com/auth/drive.readonly",
        "https://www.googleapis.com/auth/userinfo.email"
    ]

    // Google API URLs
    static let googleAuthURL = "https://accounts.google.com/o/oauth2/v2/auth"
    static let googleTokenURL = "https://oauth2.googleapis.com/token"
    static let googleUserInfoURL = "https://www.googleapis.com/oauth2/v2/userinfo"
    static let sheetsBaseURL = "https://sheets.googleapis.com/v4/spreadsheets"
    static let driveFilesURL = "https://www.googleapis.com/drive/v3/files"

    // Keychain
    static let keychainService = "com.storeconnect.timetracker"
    static let keychainAccount = "google-token"

    // UserDefaults keys
    static let selectedSpreadsheetID = "selectedSpreadsheetID"
    static let selectedSpreadsheetName = "selectedSpreadsheetName"
    static let selectedTabName = "selectedTabName"
    static let selectedTabID = "selectedTabID"
    static let savedActions = "savedActions"
    static let lastDescription = "lastDescription"

    // Sheet headers
    static let sheetHeaders = ["Date", "Start Time", "End Time", "Description"]

    // Activity monitoring
    static let inactivityThreshold: TimeInterval = 900 // 15 minutes
    static let activityCheckInterval: TimeInterval = 30 // check every 30 seconds
}
