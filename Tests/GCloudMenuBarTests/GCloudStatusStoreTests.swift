import Foundation
import Testing
@testable import GCloudMenuBar

@MainActor
struct GCloudStatusStoreTests {
    @Test func loginReplacesAnInFlightCheckAndIgnoresItsLateResult() async throws {
        let service = Service()
        let store = GCloudStatusStore(service: service)
        var pending: CheckedContinuation<GCloudStatus, Never>?
        service.fetch = { await withCheckedContinuation { pending = $0 } }
        store.check()
        store.check()
        try await waitUntil { pending != nil }
        #expect(service.checks == 1)

        service.fetch = { .init(cli: .ready, adc: .ready) }
        store.signIn(.cli)
        try await waitUntil { !store.isChecking && store.signingIn == nil }
        #expect(service.checks == 2)
        pending?.resume(returning: .init(cli: .signedOut, adc: .signedOut))
        await Task.yield()
        #expect(store.status.cli == .ready)
        #expect(store.checkedAt != nil)
        store.check(ifOlderThan: 60)
        #expect(!store.isChecking)
    }

    @Test func abandonedLoginDoesNotBlockChecksOrAnotherAttempt() async throws {
        let service = Service()
        let store = GCloudStatusStore(service: service)
        service.authenticate = { try await Task.sleep(for: .seconds(30)) }
        store.signIn(.adc)
        store.signIn(.cli)
        store.check()
        try await waitUntil { !store.isChecking && !service.logins.isEmpty }
        #expect(service.logins == [.adc])
        #expect(store.signingIn == .adc)
        #expect(store.status.cli == .ready)

        store.cancelLogin()
        try await waitUntil { store.signingIn == nil }
        #expect(store.loginFailure == nil)
        service.authenticate = { throw LoginFailure.timedOut }
        store.signIn(.cli)
        try await waitUntil { store.signingIn == nil }
        #expect(store.loginFailure == .timedOut)
        #expect(service.logins == [.adc, .cli])
        await store.stop()
    }

    @Test func quitCancelsBothOperationsAndExternalADCIsLeftAlone() async throws {
        let service = Service(usesADCOverride: true)
        let store = GCloudStatusStore(service: service)
        service.authenticate = { try await Task.sleep(for: .seconds(30)) }
        service.fetch = {
            try? await Task.sleep(for: .seconds(30))
            return GCloudStatus(cli: .ready, adc: .ready)
        }
        store.signIn(.adc)
        #expect(store.signingIn == nil)
        store.signIn(.cli)
        store.check()
        try await waitUntil { service.checks == 1 && service.logins == [.cli] }
        await store.stop()
        #expect(!store.isChecking)
        #expect(store.checkedAt == nil)
        #expect(store.signingIn == nil)
        #expect(store.loginFailure == nil)
    }

    private func waitUntil(_ done: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !done() {
            try #require(ContinuousClock.now < deadline)
            await Task.yield()
        }
    }

    @MainActor
    private final class Service: GCloudServing {
        nonisolated let usesADCOverride: Bool
        var checks = 0
        var logins: [Credential] = []
        var fetch: () async -> GCloudStatus = { .init(cli: .ready, adc: .signedOut) }
        var authenticate: () async throws -> Void = {}

        init(usesADCOverride: Bool = false) {
            self.usesADCOverride = usesADCOverride
        }

        func fetchStatus() async -> GCloudStatus {
            checks += 1
            return await fetch()
        }

        func login(_ credential: Credential) async throws {
            logins.append(credential)
            try await authenticate()
        }
    }
}
