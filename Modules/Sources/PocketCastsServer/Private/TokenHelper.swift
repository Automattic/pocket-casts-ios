import Foundation
import PocketCastsUtils
#if os(iOS)
import UIKit
#elseif os(watchOS)
import WatchKit
#endif

class TokenHelper: @unchecked Sendable {

    static let shared = TokenHelper(urlConnection: URLConnection(handler: URLSession.shared))

    private let urlConnection: URLConnection
    private let tokenRefresher: TokenRefresher

    init(urlConnection: URLConnection, tokenRefresher: TokenRefresher = .shared) {
        self.urlConnection = urlConnection
        self.tokenRefresher = tokenRefresher
    }

    func callSecureUrl(request: URLRequest, completion: @escaping ((HTTPURLResponse?, Data?, Error?) -> Void)) {
        DispatchQueue.global().async { [weak self] in
            self?.performCallSecureUrl(request: request, retryOnUnauthorized: true, completion: completion)
        }
    }

    /// Makes an authentication URL request and returns the response and data asynchronously
    /// - Parameter request: The URLRequest to execute using URLConnection
    /// - Returns: A tuple containing the HTTPURLResponse and Data
    /// - Throws: Any error returned from the URLConnection
    func callSecureUrl(request: URLRequest) async throws -> (HTTPURLResponse?, Data?) {
        try await performCallSecureUrl(request: request)
    }

    private func performCallSecureUrl(request: URLRequest, rejectedToken: String? = nil, retryOnUnauthorized: Bool = true, completion: @escaping ((HTTPURLResponse?, Data?, Error?) -> Void)) {
        var mutableRequest = request

        mutableRequest.addUserAgent()

        var token: String?
        if SyncManager.isUserLoggedIn() {
            guard let validToken = (rejectedToken == nil ? ServerSettings.syncingV2Token : nil) ?? acquireToken(replacing: rejectedToken) else {
                completion(nil, nil, nil)
                return
            }

            token = validToken
            mutableRequest.setValue("Bearer \(validToken)", forHTTPHeaderField: ServerConstants.HttpHeaders.authorization)
        }

        urlConnection.send(request: mutableRequest) { [weak self] data, response, error in
            guard let httpResponse = response as? HTTPURLResponse else {
                completion(nil, nil, error)
                return
            }

            if httpResponse.statusCode == ServerConstants.HttpConstants.unauthorized {
                if SyncManager.isUserLoggedIn(), retryOnUnauthorized {
                    FileLog.shared.addMessage("TokenHelper: Retrying 401 unauthorized url: \(request.url?.absoluteString ?? "unknown")")
                    // This closure runs on the session's serial delegate queue. The retry calls `acquireToken(replacing:)`,
                    // which blocks until the token request's own completion handler has run on that same queue. Retrying
                    // here would deadlock the retry and every other request on the session, so hop off the queue first.
                    DispatchQueue.global().async {
                        self?.performCallSecureUrl(request: request, rejectedToken: token, retryOnUnauthorized: false, completion: completion)
                    }
                } else {
                    completion(httpResponse, nil, error)
                }

                return
            }

            completion(httpResponse, data, error)
        }
    }

    private func performCallSecureUrl(request: URLRequest, rejectedToken: String? = nil, retryOnUnauthorized: Bool = true) async throws -> (HTTPURLResponse?, Data?) {
        var mutableRequest = request

        mutableRequest.addUserAgent()

        var token: String?
        if SyncManager.isUserLoggedIn() {
            guard let validToken = await validToken(replacing: rejectedToken) else {
                return (nil, nil)
            }

            token = validToken
            mutableRequest.setValue("Bearer \(validToken)", forHTTPHeaderField: ServerConstants.HttpHeaders.authorization)
        }

        let (data, response) = try await urlConnection.send(request: mutableRequest)
        guard let httpResponse = response as? HTTPURLResponse else {
            return (nil, nil)
        }

        if httpResponse.statusCode == ServerConstants.HttpConstants.unauthorized {
            if SyncManager.isUserLoggedIn(), retryOnUnauthorized {
                FileLog.shared.addMessage("TokenHelper: Retrying 401 unauthorized url: \(request.url?.absoluteString ?? "unknown")")
                return try await performCallSecureUrl(request: request, rejectedToken: token, retryOnUnauthorized: false)
            }

            return (httpResponse, nil)
        }

        return (httpResponse, data)
    }

    func acquireToken(replacing rejectedToken: String? = nil) -> String? {
        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var token: String?

        Task {
            token = await validToken(replacing: rejectedToken)
            semaphore.signal()
        }

        semaphore.wait()
        return token
    }

    func validToken(replacing rejectedToken: String? = nil) async -> String? {
        await tokenRefresher.token(replacing: rejectedToken) { [self] in
            await refreshToken()
        }
    }

    private func refreshToken() async -> String? {
        var refreshError: Error?
        do {
            let authenticationResponse = try await requestAuthentication()
            if let token = authenticationResponse?.token, !token.isEmpty {
                ServerSettings.syncingV2Token = token
                ServerSettings.setRefreshToken(authenticationResponse?.refreshToken)
                return token
            }
        } catch {
            refreshError = error
        }

        if await Self.isApplicationBackgrounded() {
            FileLog.shared.addMessage("TokenHelper: Skipped logout in background due to error: \(String(describing: refreshError))")
        } else {
            // if the user doesn't have an email and password or SSO token, they aren't going to be able to acquire a sync token
            switch refreshError as? APIError {
            case APIError.TOKEN_DEAUTH?, APIError.PERMISSION_DENIED?:
                tokenCleanUp()
            default:
                // Do nothing so the user is not disrupted in the case of non-auth errors
                FileLog.shared.addMessage("TokenHelper: Unable to acquire token but avoided logout due to error: \(String(describing: refreshError))")
            }
        }

        return nil
    }

    @MainActor
    private static func isApplicationBackgrounded() -> Bool {
        #if os(iOS)
        return UIApplication.shared.applicationState == .background
        #elseif os(watchOS)
        return WKApplication.shared().applicationState == .background
        #else
        return false
        #endif
    }

    // MARK: - Email / Password Token

    func acquirePasswordToken() async throws -> AuthenticationResponse? {
        guard let email = ServerSettings.syncingEmail(), let password = ServerSettings.syncingPassword() else {
            // if the user doesn't have an email and password, then we'll check if they're using SSO
            return nil
        }

        let url = ServerHelper.asUrl(ServerConstants.Urls.api() + "user/login")
        do {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30.seconds)
            request.httpMethod = "POST"
            request.addValue("application/octet-stream", forHTTPHeaderField: ServerConstants.HttpHeaders.accept)
            request.setValue("application/octet-stream", forHTTPHeaderField: ServerConstants.HttpHeaders.contentType)
            request.addLocalizationHeaders()
            request.addUserAgent()

            var loginRequest = Api_UserLoginRequest()
            loginRequest.email = email
            loginRequest.password = password
            loginRequest.scope = ServerConstants.Values.apiScope
            let data = try loginRequest.serializedData()
            request.httpBody = data

            let (responseData, response) = try await urlConnection.send(request: request)
            guard let validData = responseData, let httpResponse = response as? HTTPURLResponse else {
                FileLog.shared.addMessage("TokenHelper: Unable to acquire token")
                return nil
            }

            if httpResponse.statusCode == ServerConstants.HttpConstants.ok {
                let userLoginResponse = try Api_UserLoginResponse(serializedBytes: validData)
                return AuthenticationResponse(from: userLoginResponse)
            }

            if httpResponse.statusCode == ServerConstants.HttpConstants.unauthorized {
                FileLog.shared.addMessage("TokenHelper logging user out, invalid password")
                SyncManager.signout()
            }

            let errorResponse = ApiServerHandler.extractErrorResponse(data: responseData, response: response, error: nil)
            throw errorResponse ?? .UNKNOWN
        } catch {
            FileLog.shared.addMessage("TokenHelper acquireToken failed \(error.localizedDescription)")
            throw error
        }
    }

    func requestAuthentication() async throws -> AuthenticationResponse? {
        if let authenticationResponse = try await acquirePasswordToken() {
            return authenticationResponse
        }

        return try await acquireIdentityToken()
    }

    // MARK: - SSO Identity Token

    private func acquireIdentityToken() async throws -> AuthenticationResponse {
        return try await ApiServerHandler.shared.refreshIdentityToken()
    }

    // MARK: Cleanup

    private func tokenCleanUp() {
        var logMessages = [String]()

        defer {
            FileLog.shared.addMessage("Acquire Token was called, however the user has \(logMessages.joined(separator: ", ")).")
        }

        if ServerSettings.syncingEmail() == nil {
            logMessages.append("no email address")
        }

        if ServerSettings.syncingPassword() == nil {
            logMessages.append("no password")
        }

        do {
            if try ServerSettings.refreshToken() == nil {
                logMessages.append("no SSO token")
            }
        } catch {
            if case let KeychainHelper.KeychainError.status(status) = error, status == errSecInteractionNotAllowed {
                logMessages.append("no SSO token")
                FileLog.shared.addMessage("Acquire Token was called, however the user has \(logMessages.joined(separator: ", ")).")
                return
            }
        }

        FileLog.shared.addMessage("Sync account is in a weird state, logging user out")
        SyncManager.signout()
    }
}
