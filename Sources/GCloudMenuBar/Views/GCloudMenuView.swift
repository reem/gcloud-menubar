import AppKit
import SwiftUI

struct GCloudMenuView: View {
    @ObservedObject var store: GCloudStatusStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                CloudMark()
                    .frame(width: 28, height: 23)
                    .accessibilityHidden(true)
                Text("Google Cloud")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Button { store.check() } label: {
                    if store.isChecking {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .frame(width: 24, height: 24)
                .buttonStyle(.borderless)
                .disabled(store.isChecking)
                .keyboardShortcut("r")
                .help("Check both logins (⌘R)")
                .accessibilityLabel("Check both logins")
            }

            VStack(alignment: .leading, spacing: 0) {
                if store.status.cli == .unavailable(.missingCLI) {
                    missingCLI
                } else {
                    credentialRow(.cli)
                    Divider().padding(.horizontal, 12)
                    credentialRow(.adc)
                }
            }
            .background(.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.08)))

            if let failure = store.loginFailure {
                HStack(alignment: .firstTextBaseline) {
                    Text(failure.message)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button { store.dismissFailure() } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
                }
            }

            HStack {
                if store.isChecking {
                    Text("Checking credentials…")
                } else if let checkedAt = store.checkedAt {
                    Text("Checked \(checkedAt, format: .dateTime.hour().minute().second())")
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .keyboardShortcut("q")
                    .help("Quit Google Cloud (⌘Q)")
            }
            .foregroundStyle(.secondary)
            .font(.callout)
            .padding(.horizontal, 3)
        }
        .padding(16)
        .frame(width: 350)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func credentialRow(_ credential: Credential) -> some View {
        let status = store.status[credential]
        let signingIn = store.signingIn == credential
        let overridden = credential == .adc && store.usesADCOverride

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: credential == .cli ? "terminal" : "key.horizontal")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 4) {
                    Text(credential.title).font(.headline)
                    HStack(spacing: 5) {
                        if signingIn || status == .checking {
                            ProgressView().controlSize(.mini)
                        } else {
                            Circle().fill(status.color).frame(width: 7, height: 7)
                        }
                        Text(signingIn ? "Waiting for browser…" : status.label)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if signingIn {
                    Button("Cancel") { store.cancelLogin() }
                        .keyboardShortcut(.cancelAction)
                } else if store.supportsLogin(credential) {
                    let button = Button { store.signIn(credential) } label: {
                        HStack(spacing: 4) {
                            Text(status == .ready ? "Sign in again" : "Sign in")
                            Image(systemName: "arrow.up.right").font(.caption2.weight(.semibold))
                        }.fixedSize()
                    }
                    Group {
                        if status.needsSignIn {
                            button.buttonStyle(.borderedProminent)
                        } else {
                            button.buttonStyle(.bordered)
                        }
                    }
                    .controlSize(.small)
                    .disabled(store.signingIn != nil)
                    .accessibilityLabel("Sign in to \(credential.title)")
                    .help(credential == .cli ? "gcloud auth login" : "gcloud auth application-default login")
                }
            }

            if credential == .cli {
                if store.status.usesCLIFile { detail("Using a credential file") }
                if let account = store.status.account {
                    detail(account).accessibilityLabel("Account \(account)")
                }
                if let project = store.status.project {
                    detail("Project · \(project)")
                }
            } else if overridden {
                detail("Using GOOGLE_APPLICATION_CREDENTIALS")
                    .help("Browser sign-in writes the default file. Unset the override to use it.")
            }
        }
        .padding(13)
    }

    private func detail(_ value: String) -> some View {
        Text(verbatim: value)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            .help(value)
            .padding(.leading, 32)
    }

    private var missingCLI: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("gcloud not found", systemImage: "exclamationmark.triangle")
                .font(.headline)
            Text("Install the Google Cloud CLI, then check again.")
                .fixedSize(horizontal: false, vertical: true)
            Link("Installation instructions ↗", destination: URL(string: "https://docs.cloud.google.com/sdk/docs/install")!)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }
}

extension Credential {
    var title: String { self == .cli ? "gcloud CLI" : "Application Default" }
}

extension CredentialStatus {
    var label: String {
        switch self {
        case .checking: "Checking…"
        case .ready: "Ready"
        case .signedOut: "Not signed in"
        case .needsLogin: "Sign-in required"
        case .unavailable(.network): "Connection failed"
        case .unavailable(.timeout): "Check timed out"
        case .unavailable(.permissionDenied): "Access denied"
        case .unavailable(.invalidConfiguration): "Check configuration"
        case .unavailable(.externalToken): "External token · unverified"
        case .unavailable(.disabled): "Credentials disabled"
        case .unavailable(.invalidCredentialFile): "Check credential file"
        case .unavailable(.missingCLI): "gcloud not found"
        case .unavailable(.unknown): "Couldn’t verify"
        }
    }

    fileprivate var color: Color {
        if self == .ready { return .green }
        return needsSignIn ? .orange : .secondary
    }
}

private extension LoginFailure {
    var message: String {
        switch self {
        case .missingCLI: "Couldn’t find gcloud. Check the CLI installation."
        case .timedOut: "Sign-in timed out after five minutes. Try again."
        case .network: "Check your connection and try signing in again."
        case .failed: "Sign-in didn’t finish. Try again in your browser."
        }
    }
}
