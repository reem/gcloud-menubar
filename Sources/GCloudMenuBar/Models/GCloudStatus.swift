import Foundation

enum Credential: Sendable {
    case cli, adc
}

enum CredentialStatus: Equatable, Sendable {
    case checking
    case ready
    case signedOut
    case needsLogin
    case unavailable(Reason)

    enum Reason: Sendable {
        case missingCLI, network, timeout, permissionDenied, invalidConfiguration, unknown
        case externalToken, invalidCredentialFile, disabled
    }

    var needsSignIn: Bool {
        self == .signedOut || self == .needsLogin
    }
}

struct GCloudStatus: Equatable, Sendable {
    var cli: CredentialStatus = .checking
    var adc: CredentialStatus = .checking
    var account: String?
    var project: String?
    var usesCLIFile = false

    subscript(_ credential: Credential) -> CredentialStatus {
        credential == .cli ? cli : adc
    }

    var needsSignIn: Bool {
        cli.needsSignIn || adc.needsSignIn
    }
}

enum LoginFailure: Error {
    case missingCLI, timedOut, network, failed
}
