import SwiftUI

struct DeviceFlowView: View {
    @State private var deviceFlow = DeviceFlowService()
    @State private var codeCopied = false
    var onSuccess: (String) -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            content
            Divider()
            footer
        }
        .frame(width: 420)
        .frame(minHeight: 200)
        .onAppear {
            deviceFlow.startDeviceFlow()
        }
        .onChange(of: deviceFlow.state) { _, newState in
            if case .success(let token) = newState {
                onSuccess(token)
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch deviceFlow.state {
        case .idle, .requestingCode:
            ProgressView("Connecting to GitHub...")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(height: 180)

        case .waitingForUser(let userCode, let verificationUri):
            waitingView(userCode: userCode, verificationUri: verificationUri)

        case .success:
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.green)
                Text("Signed in successfully!")
                    .font(.title3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(height: 180)

        case .failed(let message):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.red)

                Text("Sign-in Failed")
                    .font(.title3)
                    .fontWeight(.semibold)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button("Try Again") {
                    codeCopied = false
                    deviceFlow.reset()
                    deviceFlow.startDeviceFlow()
                }
                .buttonStyle(.bordered)
            }
            .padding(24)
        }
    }

    private func waitingView(userCode: String, verificationUri: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "person.badge.key.fill")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)

            Text("Sign in with GitHub")
                .font(.title3)
                .fontWeight(.semibold)

            Text("Enter this code on GitHub:")
                .foregroundStyle(.secondary)

            // User code with copy button
            HStack(spacing: 8) {
                Text(userCode)
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .textSelection(.enabled)

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(userCode, forType: .string)
                    codeCopied = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        codeCopied = false
                    }
                } label: {
                    Image(systemName: codeCopied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help(codeCopied ? "Copied!" : "Copy code")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 12))

            Button("Open GitHub") {
                if let url = URL(string: verificationUri) {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)

            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Waiting for authorization...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        }
        .padding(24)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Button("Cancel") {
                deviceFlow.cancel()
                onCancel()
            }
            .keyboardShortcut(.cancelAction)
            Spacer()
        }
        .padding()
    }
}
