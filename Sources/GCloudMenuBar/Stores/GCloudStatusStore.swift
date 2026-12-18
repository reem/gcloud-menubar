import Combine
import Foundation

@MainActor
final class GCloudStatusStore: ObservableObject {
    @Published private(set) var status = GCloudStatus()
    @Published private(set) var checkedAt: Date?
    @Published private(set) var signingIn: Credential?
    @Published private(set) var loginFailure: LoginFailure?
    @Published private var checkTask: Task<Void, Never>?

    private var loginTask: Task<Void, Never>?
    private let service: any GCloudServing

    init(service: any GCloudServing) {
        self.service = service
    }

    var isChecking: Bool { checkTask != nil }
    var usesADCOverride: Bool { service.usesADCOverride }

    func supportsLogin(_ credential: Credential) -> Bool {
        if credential == .adc { return !usesADCOverride }
        return !status.usesCLIFile && status.cli != .unavailable(.externalToken) && status.cli != .unavailable(.disabled)
    }

    func check(ifOlderThan age: TimeInterval = 0) {
        guard !isChecking else { return }
        if let checkedAt, age > 0, (0..<age).contains(-checkedAt.timeIntervalSinceNow) { return }

        checkTask = Task {
            let result = await service.fetchStatus()
            guard !Task.isCancelled else { return }
            status = result
            checkedAt = Date()
            checkTask = nil
        }
    }

    func signIn(_ credential: Credential) {
        guard signingIn == nil, supportsLogin(credential) else { return }
        signingIn = credential
        loginFailure = nil
        loginTask = Task {
            defer {
                signingIn = nil
                loginTask = nil
            }
            do {
                try await service.login(credential)
            } catch {
                if !Task.isCancelled {
                    loginFailure = error as? LoginFailure ?? .failed
                }
            }
            guard !Task.isCancelled else { return }
            // A check begun before the browser callback may still have the old credentials.
            checkTask?.cancel()
            checkTask = nil
            check()
        }
    }

    func cancelLogin() {
        loginTask?.cancel()
    }

    func dismissFailure() {
        loginFailure = nil
    }

    func stop() async {
        checkTask?.cancel()
        loginTask?.cancel()
        await checkTask?.value
        await loginTask?.value
        checkTask = nil
    }
}
