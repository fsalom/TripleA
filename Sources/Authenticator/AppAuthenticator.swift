import Foundation

@available(macOS 15.0, *)
public actor AppAuthenticator {
    private var storage: TokenStorageProtocol
    private var card: AuthenticationCardProtocol
    private var refreshTask: Task<String, Error>?

    public init(storage: TokenStorageProtocol,
                card: AuthenticationCardProtocol) {
        self.storage = storage
        self.card = card
    }

    private func renewToken() async throws -> String {
        if let refreshTask = refreshTask {
            return try await refreshTask.value
        }
        let task = Task { () throws -> String in
            defer { refreshTask = nil }
            guard let refreshToken = storage.refreshToken?.value else {
                throw AuthError.tokenNotFound
            }
            do {
                let tokens = try await card.getNewTokens(with: refreshToken)
                self.storage.accessToken = tokens.accessToken
                self.storage.refreshToken = tokens.refreshToken
                return tokens.accessToken.value
            } catch {
                if error.isConnectivityFailure {
                    // No network is not an invalid session: keep the tokens so it can be retried later.
                    throw AuthError.noInternet
                }
                try await self.logout()
                throw AuthError.refreshFailed
            }
        }
        self.refreshTask = task
        return try await task.value
    }
}

@available(macOS 15.0, *)
extension AppAuthenticator: AuthenticatorProtocol {
    public func isLogged() async -> Bool {
        return storage.refreshToken?.isValid ?? false
    }
    
    public func get(token type: TokenType) async throws -> Token? {
        return switch type {
        case .access:
            storage.accessToken
        case .refresh:
            storage.refreshToken
        }
    }

    public func set(token: Token, for type: TokenType) async throws {
        switch type {
        case .access:
            storage.accessToken = token
        case .refresh:
            storage.refreshToken = token
        }
    }

    // MARK: - validToken - check if token is valid or refresh token otherwise
    /**
     Return a valid token or try to get it from storage or remote data source

     - Returns: valid access token
     - Throws: An error of type `CustomError`  with extra info and show login screen
    */
    public func getCurrentToken() async throws -> String {
        if let accessToken = storage.accessToken {
            if accessToken.isValid {
                return accessToken.value
            } else if let refreshToken = storage.refreshToken, refreshToken.isValid {
                return try await renewToken()
            }
        }
        try await logout()
        throw AuthError.refreshFailed
    }

    // MARK: - validToken - check if token is valid or refresh token otherwise
    /**
    Call to login if needed and get token

     - Throws: An error of type `CustomError`  with extra info
    */
    public func getNewToken(with parameters: [String : Any] = [:], endpoint: Endpoint? = nil) async throws {
        let tokens = try await card.getTokensWithLogin(with: parameters, endpoint: endpoint)
        self.storage.accessToken = tokens.accessToken
        self.storage.refreshToken = tokens.refreshToken
    }

    // MARK: - logout
    /**
     Remove data and go to start view controller
     */
    public func logout() async throws {
        try await card.logout()
        self.storage.removeAll()
    }
}
