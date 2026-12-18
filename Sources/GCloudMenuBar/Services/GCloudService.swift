import Foundation

protocol GCloudServing: Sendable {
    var usesADCOverride: Bool { get }
    func fetchStatus() async -> GCloudStatus
    func login(_ credential: Credential) async throws
}

struct GCloudService: GCloudServing {
    private let environment: [String: String]
    private let runner = CommandRunner()

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        var environment = environment
        // LaunchAgents normally inherit only the system search path.
        let directories = [
            environment["PATH"] ?? "", home.appendingPathComponent("google-cloud-sdk/bin").path,
            "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
        ]
        environment["PATH"] = directories.joined(separator: ":").split(separator: ":")
            .filter { $0.hasPrefix("/") }.joined(separator: ":")
        environment["CLOUDSDK_COMPONENT_MANAGER_DISABLE_UPDATE_CHECK"] = "true"
        self.environment = environment
    }

    var usesADCOverride: Bool {
        environment["GOOGLE_APPLICATION_CREDENTIALS"]?.isEmpty == false
    }

    private var executable: URL? {
        environment["PATH"]?.split(separator: ":")
            .map { URL(fileURLWithPath: String($0)).appendingPathComponent("gcloud") }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    func fetchStatus() async -> GCloudStatus {
        guard let executable else {
            return GCloudStatus(cli: .unavailable(.missingCLI), adc: .unavailable(.missingCLI))
        }
        async let cli = checkCLI(executable)
        async let adc = checkADC(executable)
        var status = await cli
        status.adc = await adc
        return status
    }

    func login(_ credential: Credential) async throws {
        guard let executable else { throw LoginFailure.missingCLI }
        let args = credential == .cli ? ["auth", "login"] : ["auth", "application-default", "login"]
        do {
            let result = try await run(executable, args + ["--launch-browser"], timeout: .seconds(300))
            guard result.exitCode == 0 else {
                if CredentialStatus.failure(result.standardError) == .unavailable(.network) {
                    throw LoginFailure.network
                }
                throw LoginFailure.failed
            }
        } catch CommandError.timedOut {
            throw LoginFailure.timedOut
        }
    }

    private func checkCLI(_ executable: URL) async -> GCloudStatus {
        // print-access-token can reuse a cached token after the session stops refreshing.
        // Project only configuration fields. The full helper response contains credentials.
        let fields = [
            "core.account", "core.project", "auth.access_token_file", "auth.disable_credentials",
            "auth.credential_file_override", "auth.impersonate_service_account",
        ].map { "configuration.properties.\($0)" }.joined(separator: ",")
        let failure: CredentialStatus
        do {
            let result = try await run(
                executable, ["config", "config-helper", "--force-auth-refresh", "--format=json(\(fields))"],
                captureOutput: true
            )
            if result.exitCode == 0 {
                let context = try JSONDecoder().decode(Context.self, from: Data(result.standardOutput.utf8))
                return cliStatus(properties: context.configuration.properties)
            }
            failure = .failure(result.standardError)
        } catch CommandError.timedOut {
            return GCloudStatus(cli: .unavailable(.timeout))
        } catch {
            return GCloudStatus(cli: .unavailable(.unknown))
        }

        // The helper omits configuration on failure. Keep the selected account identifiable.
        if environment["CLOUDSDK_AUTH_CREDENTIAL_FILE_OVERRIDE"]?.isEmpty == false {
            return GCloudStatus(cli: failure.forCredentialFile, usesCLIFile: true)
        }
        async let account = get("account", executable)
        async let project = get("project", executable)
        return await GCloudStatus(cli: failure, account: account, project: project)
    }

    private func cliStatus(properties: [String: [String: String]]) -> GCloudStatus {
        let auth = properties["auth"] ?? [:]
        var status = GCloudStatus(cli: .ready, project: properties["core"]?["project"])
        if let disabled = auth["disable_credentials"], ["true", "1", "yes", "on"].contains(disabled.lowercased()) {
            status.cli = .unavailable(.disabled)
        } else if auth["access_token_file"] != nil || environment["CLOUDSDK_AUTH_ACCESS_TOKEN"]?.isEmpty == false {
            status.cli = .unavailable(.externalToken)
        } else {
            status.usesCLIFile = auth["credential_file_override"] != nil
            if let target = auth["impersonate_service_account"]?.split(separator: ",").last {
                status.account = target.trimmingCharacters(in: .whitespaces)
            } else if !status.usesCLIFile {
                status.account = properties["core"]?["account"]
            }
        }
        return status
    }

    private struct Context: Decodable {
        let configuration: Configuration

        struct Configuration: Decodable {
            let properties: [String: [String: String]]
        }
    }

    private func get(_ key: String, _ executable: URL) async -> String? {
        guard let result = try? await run(
            executable, ["config", "get", key], captureOutput: true, timeout: .seconds(4)
        ), result.exitCode == 0 else { return nil }
        let value = result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value == "(unset)" ? nil : value
    }

    private func checkADC(_ executable: URL) async -> CredentialStatus {
        do {
            let result = try await run(executable, ["auth", "application-default", "print-access-token"])
            guard result.exitCode != 0 else { return .ready }
            let failure = CredentialStatus.failure(result.standardError)
            return usesADCOverride ? failure.forCredentialFile : failure
        } catch CommandError.timedOut {
            return .unavailable(.timeout)
        } catch {
            return .unavailable(.unknown)
        }
    }

    private func run(
        _ executable: URL, _ arguments: [String], captureOutput: Bool = false, timeout: Duration = .seconds(15)
    ) async throws -> CommandResult {
        try await runner.run(
            executable: executable, arguments: arguments + ["--quiet"], environment: environment,
            captureOutput: captureOutput, timeout: timeout
        )
    }
}

extension CredentialStatus {
    fileprivate var forCredentialFile: Self {
        needsSignIn || self == .unavailable(.invalidConfiguration) ? .unavailable(.invalidCredentialFile) : self
    }

    static func failure(_ diagnostics: String) -> Self {
        // The generic "Please run gcloud auth login" footer also appears on transport errors.
        let text = diagnostics.lowercased()
        func contains(_ markers: String...) -> Bool {
            markers.contains { text.contains($0) }
        }

        if contains("timed out", "timeout") { return .unavailable(.timeout) }
        if contains("connection", "network is unreachable", "name resolution", "failed to resolve",
                    "nodename nor servname", "ssl error", "certificate verify failed") {
            return .unavailable(.network)
        }
        if contains("permission_denied", "permission denied", "access denied", "access_denied", "forbidden") {
            return .unavailable(.permissionDenied)
        }
        if contains("do not currently have an active account selected", "default credentials were not found",
                    "does not have any valid credentials", "could not automatically determine credentials") {
            return .signedOut
        }
        if contains("invalid_grant", "invalid_rapt", "rapt_required", "reauthentication failed",
                    "reauthentication is needed", "reauth is required", "to complete reauthentication",
                    "token has been expired or revoked") {
            return .needsLogin
        }
        if contains("was not found", "is not a valid json", "invalid json", "unrecognized arguments",
                    "invalid choice", "failed to load") {
            return .unavailable(.invalidConfiguration)
        }
        return .unavailable(.unknown)
    }
}
