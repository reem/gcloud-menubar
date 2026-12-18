import Foundation
import os

struct CommandResult: Sendable {
    let exitCode: Int32
    let standardOutput: String
    let standardError: String
}

enum CommandError: Error {
    case timedOut
}

struct CommandRunner: Sendable {
    func run(
        executable: URL,
        arguments: [String],
        environment: [String: String],
        captureOutput: Bool,
        timeout: Duration
    ) async throws -> CommandResult {
        try Task.checkCancellation()
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice

        let output = captureOutput ? try CommandOutput() : nil
        let diagnostics = try CommandOutput()
        process.standardOutput = output?.pipe ?? FileHandle.nullDevice
        process.standardError = diagnostics.pipe

        let (exits, signal) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = { child in
            signal.yield(child.terminationStatus)
            signal.finish()
        }
        try process.run()
        let watchdog = Task {
            try await Task.sleep(for: timeout)
            signal.finish()
        }
        defer { watchdog.cancel() }

        guard let status = await exits.first(where: { _ in true }) else {
            await stop(process)
            try Task.checkCancellation()
            throw CommandError.timedOut
        }
        try Task.checkCancellation()
        return CommandResult(
            exitCode: status,
            standardOutput: output?.finish() ?? "",
            standardError: diagnostics.finish()
        )
    }

    private func stop(_ process: Process) async {
        guard process.isRunning else { return }
        process.terminate()
        // Give gcloud a chance to clean up even when the calling task was cancelled.
        await Task {
            for _ in 0..<10 {
                guard process.isRunning else { return }
                try? await Task.sleep(for: .milliseconds(25))
            }
            if process.isRunning {
                let pid = process.processIdentifier
                kill(getpgid(pid) == pid ? -pid : pid, SIGKILL)
            }
        }.value
    }
}

private final class CommandOutput: Sendable {
    let pipe = Pipe()
    private let buffer = OSAllocatedUnfairLock(initialState: Data())
    private let limit = 64 * 1024

    init() throws {
        // A helper launched by gcloud can keep a pipe open after gcloud exits.
        let reader = pipe.fileHandleForReading
        guard fcntl(reader.fileDescriptor, F_SETFL, O_NONBLOCK) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        reader.readabilityHandler = { [weak self] _ in self?.drain() }
    }

    deinit {
        pipe.fileHandleForReading.readabilityHandler = nil
    }

    func finish() -> String {
        pipe.fileHandleForReading.readabilityHandler = nil
        drain()
        return buffer.withLock { String(decoding: $0, as: UTF8.self) }
    }

    private func drain() {
        let reader = pipe.fileHandleForReading
        buffer.withLock { data in
            var bytes = [UInt8](repeating: 0, count: 8192)
            repeat {
                let count = read(reader.fileDescriptor, &bytes, bytes.count)
                if count == -1 && errno == EINTR { continue }
                if count == 0 { reader.readabilityHandler = nil }
                guard count > 0 else { return }
                data.append(contentsOf: bytes.prefix(min(count, limit - data.count)))
            } while data.count < limit
        }
    }
}
