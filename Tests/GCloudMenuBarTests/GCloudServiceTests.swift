import Foundation
import Testing
@testable import GCloudMenuBar

struct GCloudServiceTests {
    @Test func forcesRefreshAndRequestsOnlyConfigurationFields() async throws {
        try await withGCloud("""
            'config config-helper --force-auth-refresh --format=json('\
            'configuration.properties.core.account,configuration.properties.core.project,'\
            'configuration.properties.auth.access_token_file,configuration.properties.auth.disable_credentials,'\
            'configuration.properties.auth.credential_file_override,configuration.properties.auth.impersonate_service_account) --quiet')
                echo '{"configuration":{"properties":{"core":{"account":"dev@example.com","project":"sandbox"}}}}' ;;
            'auth application-default print-access-token --quiet')
                echo 'Your default credentials were not found.' >&2; exit 1 ;;
            """) { service in
            let status = await service.fetchStatus()
            #expect(status == GCloudStatus(
                cli: .ready, adc: .signedOut, account: "dev@example.com", project: "sandbox"
            ))
        }
    }

    @Test func effectiveIdentityTakesPrecedenceOverConfiguredAccount() async throws {
        try await withGCloud("""
            'config config-helper '*)
                echo '{"configuration":{"properties":{"core":{"account":"dev@example.com"},
                "auth":{"impersonate_service_account":"delegate, target@example.com"}}}}' ;;
            'auth application-default print-access-token --quiet') exit 0 ;;
            """) { service in
            let status = await service.fetchStatus()
            #expect(status.account == "target@example.com")
            #expect(status.cli == .ready)
        }
    }

    @Test func anExternalFileNeedsRepairInsteadOfBrowserLogin() async throws {
        try await withGCloud("""
            'config config-helper '*)
                echo '{"configuration":{"properties":{"core":{"account":"ignored@example.com"},
                "auth":{"credential_file_override":"/path/to/credentials"}}}}' ;;
            'auth application-default print-access-token --quiet')
                echo 'invalid_grant' >&2; exit 1 ;;
            """, environment: ["GOOGLE_APPLICATION_CREDENTIALS": "external"]) { service in
            let status = await service.fetchStatus()
            #expect(status.usesCLIFile)
            #expect(status.account == nil)
            #expect(status.adc == .unavailable(.invalidCredentialFile))
            #expect(!status.needsSignIn)
        }
    }

    @Test func expiredLoginRetainsSelectedAccountWithoutAffectingADC() async throws {
        try await withGCloud("""
            'config config-helper '*) echo 'invalid_grant: Token has been expired or revoked.' >&2; exit 1 ;;
            'config get account --quiet') echo dev@example.com ;;
            'config get project --quiet') echo '(unset)' ;;
            'auth application-default print-access-token --quiet') echo fake-token ;;
            """) { service in
            let status = await service.fetchStatus()
            #expect(status == GCloudStatus(cli: .needsLogin, adc: .ready, account: "dev@example.com"))
        }
    }

    @Test func missingAccountAndNetworkFailureAreDistinct() async throws {
        try await withGCloud("""
            'config config-helper '*) echo 'You do not currently have an active account selected.' >&2; exit 1 ;;
            'config get '*) exit 0 ;;
            'auth application-default print-access-token --quiet')
                echo 'Connection refused. Please run gcloud auth application-default login' >&2; exit 1 ;;
            """, environment: ["PATH": ""]) { service in
            let status = await service.fetchStatus()
            #expect(status == GCloudStatus(cli: .signedOut, adc: .unavailable(.network)))
        }
    }

    @Test func overridesDoNotImplyRefreshableCredentials() async throws {
        try await withGCloud("""
            'config config-helper '*)
                echo '{"configuration":{"properties":{"auth":{"access_token_file":"external"}}}}' ;;
            'auth application-default print-access-token --quiet')
                echo 'File external was not found.' >&2; exit 1 ;;
            """, environment: ["GOOGLE_APPLICATION_CREDENTIALS": "external"]) { service in
            #expect(service.usesADCOverride)
            let status = await service.fetchStatus()
            #expect(status.cli == .unavailable(.externalToken))
            #expect(status.adc == .unavailable(.invalidCredentialFile))
        }
    }

    @Test func launchesTheRequestedBrowserFlowAndReportsNetworkFailure() async throws {
        try await withGCloud("""
            'auth login --launch-browser --quiet') exit 0 ;;
            'auth application-default login --launch-browser --quiet')
                echo 'Network is unreachable' >&2; exit 1 ;;
            """) { service in
            try await service.login(.cli)
            await #expect(throws: LoginFailure.network) { try await service.login(.adc) }
        }
    }

    private func withGCloud(
        _ responses: String,
        environment: [String: String] = [:],
        test: (GCloudService) async throws -> Void
    ) async throws {
        let files = FileManager.default
        let home = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let bin = home.appendingPathComponent("google-cloud-sdk/bin")
        try files.createDirectory(at: bin, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: home) }
        let executable = bin.appendingPathComponent("gcloud")
        let script = """
            #!/bin/sh
            case "$*" in
            \(responses)
            *) exit 64 ;;
            esac
            """
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        try #require(files.isExecutableFile(atPath: executable.path))
        let defaults = ["PATH": bin.path, "HOME": home.path, "CLOUDSDK_CONFIG": home.path]
        try await test(GCloudService(environment: defaults.merging(environment) { _, value in value }, home: home))
    }
}
