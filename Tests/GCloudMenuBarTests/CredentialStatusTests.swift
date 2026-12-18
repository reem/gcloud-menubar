import Testing
@testable import GCloudMenuBar

struct CredentialStatusTests {
    @Test(arguments: [
        "There was a problem refreshing your current auth tokens: Reauthentication failed. cannot prompt during non-interactive execution.",
        "invalid_grant: Token has been expired or revoked.",
        "invalid_rapt",
        "Please run gcloud auth login to complete reauthentication.",
    ])
    func detectsManualReauthentication(message: String) {
        #expect(CredentialStatus.failure(message) == .needsLogin)
        #expect(GCloudStatus(cli: .ready, adc: .failure(message)).needsSignIn)
    }

    @Test func ambiguousFailuresNeverPromptForReauthentication() {
        for (message, reason) in [
            ("Connection reset by peer", CredentialStatus.Reason.network),
            ("PERMISSION_DENIED", .permissionDenied),
            ("Read timed out", .timeout),
            ("There was a problem refreshing your current auth tokens", .unknown),
            ("", .unknown),
        ] {
            let result = CredentialStatus.failure(message + "\nPlease run:\n  $ gcloud auth login")
            #expect(result == .unavailable(reason))
            #expect(!GCloudStatus(cli: result, adc: .ready).needsSignIn)
        }
    }
}
