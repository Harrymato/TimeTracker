import Foundation
import AuthenticationServices
import CryptoKit

@MainActor
final class GoogleAuthService: NSObject, ObservableObject {
    @Published var currentToken: GoogleToken?
    @Published var isAuthenticated = false
    @Published var userEmail: String?

    private let keychainService = KeychainService.shared

    override init() {
        super.init()
        // Try to load existing token from Keychain
        if let token = keychainService.loadToken() {
            self.currentToken = token
            self.isAuthenticated = true
        }
    }

    // MARK: - Sign In

    func signIn() async throws {
        let codeVerifier = generateCodeVerifier()
        let codeChallenge = generateCodeChallenge(from: codeVerifier)

        let scopes = Constants.oauthScopes.joined(separator: " ")

        var components = URLComponents(string: Constants.googleAuthURL)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: Constants.googleClientID),
            URLQueryItem(name: "redirect_uri", value: Constants.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]

        guard let authURL = components.url else {
            throw AuthError.invalidURL
        }

        let callbackURL = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: Constants.oauthCallbackScheme
            ) { callbackURL, error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else if let callbackURL = callbackURL {
                    continuation.resume(returning: callbackURL)
                } else {
                    continuation.resume(throwing: AuthError.noCallback)
                }
            }

            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }

        // Extract authorization code
        guard let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw AuthError.noAuthCode
        }

        // Exchange code for tokens
        let token = try await exchangeCodeForToken(code: code, codeVerifier: codeVerifier)
        self.currentToken = token
        self.isAuthenticated = true

        // Save to Keychain
        try keychainService.saveToken(token)

        // Fetch user email
        await fetchUserEmail()
    }

    // MARK: - Token Exchange

    private func exchangeCodeForToken(code: String, codeVerifier: String) async throws -> GoogleToken {
        let url = URL(string: Constants.googleTokenURL)!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params = [
            "client_id": Constants.googleClientID,
            "code": code,
            "code_verifier": codeVerifier,
            "grant_type": "authorization_code",
            "redirect_uri": Constants.redirectURI
        ]

        request.httpBody = params
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "unknown"
            throw AuthError.tokenExchangeFailed(body)
        }

        return try JSONDecoder().decode(GoogleToken.self, from: data)
    }

    // MARK: - Token Refresh

    func refreshAccessToken() async throws {
        guard let refreshToken = currentToken?.refreshToken else {
            isAuthenticated = false
            throw AuthError.noRefreshToken
        }

        let url = URL(string: Constants.googleTokenURL)!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params = [
            "client_id": Constants.googleClientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]

        request.httpBody = params
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            isAuthenticated = false
            keychainService.deleteToken()
            throw AuthError.refreshFailed
        }

        // The refresh response doesn't include a new refresh_token, keep the old one
        var newToken = try JSONDecoder().decode(GoogleToken.self, from: data)

        // Preserve existing refresh token if not provided in response
        if newToken.refreshToken == nil {
            newToken = GoogleToken(
                accessToken: newToken.accessToken,
                refreshToken: refreshToken,
                expiresIn: newToken.expiresIn,
                tokenType: newToken.tokenType,
                scope: newToken.scope
            )
        }

        self.currentToken = newToken
        try keychainService.saveToken(newToken)
    }

    // MARK: - Get Valid Access Token

    func getValidAccessToken() async throws -> String {
        guard let token = currentToken else {
            throw AuthError.notAuthenticated
        }

        if token.isExpired {
            try await refreshAccessToken()
        }

        guard let validToken = currentToken else {
            throw AuthError.notAuthenticated
        }

        return validToken.accessToken
    }

    // MARK: - Sign Out

    func signOut() {
        keychainService.deleteToken()
        currentToken = nil
        isAuthenticated = false
        userEmail = nil
    }

    // MARK: - User Info

    func fetchUserEmail() async {
        guard let accessToken = try? await getValidAccessToken() else { return }

        let url = URL(string: Constants.googleUserInfoURL)!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let email = json["email"] as? String else {
            return
        }

        self.userEmail = email
    }

    // MARK: - PKCE Helpers

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        let data = Data(verifier.utf8)
        let hash = SHA256.hash(data: data)
        return Data(hash)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - ASWebAuthenticationPresentationContextProviding

extension GoogleAuthService: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor()
    }
}

// MARK: - Errors

enum AuthError: LocalizedError {
    case invalidURL
    case noCallback
    case noAuthCode
    case tokenExchangeFailed(String)
    case noRefreshToken
    case refreshFailed
    case notAuthenticated

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid authentication URL"
        case .noCallback: return "No callback received"
        case .noAuthCode: return "No authorization code received"
        case .tokenExchangeFailed(let detail): return "Token exchange failed: \(detail)"
        case .noRefreshToken: return "No refresh token available"
        case .refreshFailed: return "Token refresh failed. Please sign in again."
        case .notAuthenticated: return "Not authenticated"
        }
    }
}
