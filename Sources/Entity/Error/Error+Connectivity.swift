import Foundation

extension Error {
    /// True when the error means the device could not reach the server (no network, timeout...),
    /// as opposed to the server rejecting the credentials.
    var isConnectivityFailure: Bool {
        if let authError = self as? AuthError, case .noInternet = authError { return true }
        guard let code = (self as? URLError)?.code else { return false }
        return [.notConnectedToInternet, .timedOut, .dataNotAllowed, .networkConnectionLost].contains(code)
    }
}
