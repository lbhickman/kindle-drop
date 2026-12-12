import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct StatusLine: View {
    let status: StatusMessage?

    var body: some View {
        HStack(spacing: 6) {
            if let status = status {
                if status.kind == .working {
                    ProgressView().scaleEffect(0.5).frame(width: 14, height: 14)
                }
                Text(status.text)
                    .font(.callout)
                    .foregroundColor(color(for: status.kind))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(" ").font(.callout)
            }
            Spacer(minLength: 0)
        }
    }

    private func color(for kind: StatusKind) -> Color {
        switch kind {
        case .info, .working: return .secondary
        case .success: return .green
        case .error: return .red
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        // Setup replaces the main screen in the same window, so the window
        // simply resizes to fit whichever screen is showing.
        Group {
            if state.showingSetup {
                SetupView()
            } else {
                MainView()
            }
        }
    }
}

struct MainView: View {
    @EnvironmentObject var state: AppState
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 14) {
            dropArea

            HStack {
                Button("Choose…") { state.chooseFiles() }
                    .disabled(state.isSending)
                Spacer()
                Button(state.isSending ? "Sending…" : "Send") { state.send() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(state.files.isEmpty || state.isSending)
            }

            StatusLine(status: state.status)

            HStack(spacing: 8) {
                Text(state.isConfigured ? "To \(state.kindleAddress)" : "Not set up yet")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text("v\(AppState.version)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button(action: { state.showingSetup = true }) {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(BorderlessButtonStyle())
                .help("Setup")
                .disabled(state.isSending)
            }
        }
        .padding(20)
        .frame(width: 470, height: 340)
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted) { providers in
            state.handleDrop(providers)
        }
    }

    private var dropArea: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(dropTargeted ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.03))
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(dropTargeted ? Color.accentColor : Color.secondary.opacity(0.5),
                              style: StrokeStyle(lineWidth: 2, dash: [7, 5]))

            if state.files.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "book.closed")
                        .font(.system(size: 40, weight: .light))
                        .foregroundColor(.secondary)
                    Text("Drop an EPUB or PDF here")
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(state.files, id: \.self) { url in
                            BookRow(url: url) { state.remove(url) }
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct BookRow: View {
    let url: URL
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "book.closed.fill")
                .foregroundColor(.accentColor)
            Text(url.deletingPathExtension().lastPathComponent)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Text(sizeText)
                .font(.caption)
                .foregroundColor(.secondary)
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(BorderlessButtonStyle())
            .help("Remove")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
    }

    private var sizeText: String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

struct SetupView: View {
    @EnvironmentObject var state: AppState
    @State private var kindle = ""
    @State private var gmail = ""
    @State private var password = ""
    @State private var message: StatusMessage?
    @State private var checking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Setup").font(.title2).bold()

            step(number: 1, title: "Your Kindle's email address") {
                Button("Open Amazon's Send to Kindle page") { state.open(Links.kindleAddress) }
                    .buttonStyle(LinkButtonStyle())
                Text("Copy the address for your Kindle and paste it here.")
                    .font(.caption).foregroundColor(.secondary)
                TextField("name_abc123@kindle.com", text: $kindle)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .disableAutocorrection(true)
            }

            step(number: 2, title: "Your Gmail") {
                TextField("you@gmail.com", text: $gmail)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .disableAutocorrection(true)
                SecureField(state.hasPassword ? "App password (saved; leave blank to keep it)"
                                              : "Gmail app password",
                            text: $password)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                HStack(spacing: 6) {
                    Button("Make an app password") { state.open(Links.appPasswords) }
                        .buttonStyle(LinkButtonStyle())
                    Text("Google needs 2-Step Verification on for this.")
                        .font(.caption).foregroundColor(.secondary)
                }
            }

            step(number: 3, title: "Let Amazon accept mail from your Gmail") {
                Button("Open Amazon's approved sender list") { state.open(Links.approvedSenders) }
                    .buttonStyle(LinkButtonStyle())
                Text("Go to Preferences, then Personal Document Settings, then Approved Personal Document E-mail List, and add your Gmail address.")
                    .font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            StatusLine(status: message)

            HStack {
                Button(checking ? "Checking…" : "Check Gmail Sign-In") { check() }
                    .disabled(checking)
                Spacer()
                Button("Cancel") { state.showingSetup = false }
                    .keyboardShortcut(.cancelAction)
                    .disabled(checking)
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(checking)
            }
        }
        .padding(24)
        .frame(width: 470)
        .onAppear {
            kindle = state.kindleAddress
            gmail = state.gmailAddress
        }
    }

    private func step<Content: View>(number: Int, title: String,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(number). \(title)").font(.headline)
            content()
        }
    }

    private func save() {
        if let problem = state.saveSetup(kindle: kindle, gmail: gmail, password: password) {
            message = StatusMessage(kind: .error, text: problem)
        } else {
            password = ""
            state.showingSetup = false
        }
    }

    private func check() {
        let address = gmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AppState.looksLikeEmail(address) else {
            message = StatusMessage(kind: .error, text: "Enter your Gmail address first.")
            return
        }
        var secret = AppState.cleanPassword(password)
        if secret.isEmpty, let saved = state.savedPassword(for: address) {
            secret = saved
        }
        guard !secret.isEmpty else {
            message = StatusMessage(kind: .error, text: "Enter your Gmail app password first.")
            return
        }
        checking = true
        message = StatusMessage(kind: .working, text: "Signing in to Gmail…")
        DispatchQueue.global(qos: .userInitiated).async {
            var result: StatusMessage
            do {
                try Mailer.checkSignIn(gmailAddress: address, appPassword: secret)
                result = StatusMessage(kind: .success, text: "Gmail sign-in works.")
            } catch {
                result = StatusMessage(kind: .error, text: error.localizedDescription)
            }
            DispatchQueue.main.async {
                message = result
                checking = false
            }
        }
    }
}
