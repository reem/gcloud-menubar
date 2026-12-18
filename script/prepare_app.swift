import AppKit

let source = URL(fileURLWithPath: CommandLine.arguments[1])
guard let identifier = Bundle(url: source)?.bundleIdentifier else {
    fatalError("Expected an application bundle")
}

// Quit normally so the old instance can stop any in-flight gcloud processes.
let instances = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
for app in instances {
    app.terminate()
}
let deadline = Date().addingTimeInterval(5)
while instances.contains(where: { !$0.isTerminated }) {
    guard Date() < deadline else {
        print("Close GCloudMenuBar and retry.")
        exit(1)
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
}

if CommandLine.arguments.count == 3 {
    let files = FileManager.default
    let target = URL(fileURLWithPath: CommandLine.arguments[2])
    let staging = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
    defer { try? files.removeItem(at: staging) }
    let copy = staging.appendingPathComponent(source.lastPathComponent)
    try files.copyItem(at: source, to: copy)
    if files.fileExists(atPath: target.path) {
        guard Bundle(url: target)?.bundleIdentifier == identifier else {
            fatalError("Refusing to replace a different application")
        }
        _ = try files.replaceItemAt(target, withItemAt: copy, options: .usingNewMetadataOnly)
    } else {
        try files.moveItem(at: copy, to: target)
    }
}
