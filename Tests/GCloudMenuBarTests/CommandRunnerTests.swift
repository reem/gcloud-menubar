import Foundation
import Testing
@testable import GCloudMenuBar

struct CommandRunnerTests {
    private func run(
        _ script: String,
        captureOutput: Bool = true,
        timeout: Duration = .seconds(5)
    ) async throws -> CommandResult {
        try await CommandRunner().run(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", script],
            environment: ["EXAMPLE": "diagnostic"],
            captureOutput: captureOutput,
            timeout: timeout
        )
    }

    @Test func separatesStreamsAndClosesInput() async throws {
        let result = try await run(#"read line && exit 1; printf config; printf "$EXAMPLE" >&2; exit 7"#)
        #expect(result.exitCode == 7)
        #expect(result.standardOutput == "config")
        #expect(result.standardError == "diagnostic")
    }

    @Test func discardsTokenOutputEvenOnFailure() async throws {
        let result = try await run("printf sensitive; printf error >&2; exit 1", captureOutput: false)
        #expect(result.standardOutput.isEmpty)
        #expect(result.standardError == "error")
    }

    @Test func boundsBothStreamsWithoutBlockingTheWriter() async throws {
        let result = try await run("""
            /usr/bin/head -c 1048576 /dev/zero
            /usr/bin/head -c 1048576 /dev/zero >&2
            """)
        #expect(result.exitCode == 0)
        #expect(result.standardOutput.utf8.count == 65536)
        #expect(result.standardError.utf8.count == 65536)
    }

    @Test func timeoutStopsAnUnresponsiveCommand() async {
        await #expect(throws: CommandError.timedOut) {
            try await run("trap '' TERM; exec /bin/sleep 10", timeout: .milliseconds(100))
        }
    }

    @Test(arguments: [Duration.zero, .milliseconds(100)])
    func cancellationBeforeOrDuringExecution(delay: Duration) async throws {
        let task = Task { try await run("exec /bin/sleep 10") }
        try await Task.sleep(for: delay)
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
