import AppKit
import Foundation
import UniformTypeIdentifiers

enum StatusKind {
    case info, working, success, error
}

struct StatusMessage {
    var kind: StatusKind
    var text: String
}

enum Links {
    /// Manage Your Content and Devices > Preferences. Its Personal Document
    /// Settings section shows the Send to Kindle address and the approved list.
    static let amazonSettings = URL(string: "https://www.amazon.com/hz/mycd/myx#/home/settings/payment")!
    /// Google's page for making an app password (needs 2-Step Verification).
    static let appPasswords = URL(string: "https://myaccount.google.com/apppasswords")!
}

final class AppState: ObservableObject {
    @Published var kindleAddress: String
    @Published var gmailAddress: String
    @Published var hasPassword: Bool
    @Published var files: [URL] = []
    @Published var status: StatusMessage?
    @Published var isSending = false
    @Published var showingSetup = false
    /// What's typed on the Setup screen, before Save.
    @Published var draftKindle = ""
    @Published var draftGmail = ""

    private let defaults = UserDefaults.standard

    init() {
        kindleAddress = defaults.string(forKey: "kindleAddress") ?? ""
        gmailAddress = defaults.string(forKey: "gmailAddress") ?? ""
        hasPassword = false
        if !gmailAddress.isEmpty {
            hasPassword = Keychain.password(account: gmailAddress) != nil
        }
        showingSetup = !isConfigured
    }

    var isConfigured: Bool {
        return !kindleAddress.isEmpty && !gmailAddress.isEmpty && hasPassword
    }

    static var version: String {
        return Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
    }

    static func looksLikeEmail(_ text: String) -> Bool {
        let parts = text.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains(".") else { return false }
        return text.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines) == nil
            && !text.contains("\"") && !text.contains("<") && !text.contains(">")
    }

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    // MARK: Setup

    /// Saves the setup. Returns an error message, or nil when saved.
    func saveSetup(kindle: String, gmail: String, password: String) -> String? {
        let kindle = kindle.trimmingCharacters(in: .whitespacesAndNewlines)
        let gmail = gmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = AppState.cleanPassword(password)

        guard AppState.looksLikeEmail(kindle) else {
            return "Enter your Kindle's email address (it ends in @kindle.com)."
        }
        guard AppState.looksLikeEmail(gmail) else {
            return "Enter your Gmail address."
        }
        let gmailChanged = gmail.lowercased() != gmailAddress.lowercased()
        if password.isEmpty && (gmailChanged || !hasPassword) {
            return "Enter your Gmail app password."
        }
        if !password.isEmpty {
            guard Keychain.save(password: password, account: gmail) else {
                return "Couldn't save the app password to your keychain."
            }
            if gmailChanged && !gmailAddress.isEmpty {
                Keychain.delete(account: gmailAddress)
            }
        }

        kindleAddress = kindle
        gmailAddress = gmail
        hasPassword = true
        defaults.set(kindle, forKey: "kindleAddress")
        defaults.set(gmail, forKey: "gmailAddress")
        status = StatusMessage(kind: .info, text: "Setup saved.")
        return nil
    }

    /// Google shows app passwords in groups of four ("abcd efgh ijkl mnop").
    static func cleanPassword(_ text: String) -> String {
        return text.components(separatedBy: CharacterSet.whitespacesAndNewlines).joined()
    }

    func savedPassword(for gmail: String) -> String? {
        return Keychain.password(account: gmail)
    }

    // MARK: Adding books

    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let type = UTType.fileURL.identifier
        let usable = providers.filter { $0.hasItemConformingToTypeIdentifier(type) }
        guard !usable.isEmpty, !isSending else { return false }
        for provider in usable {
            provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
                var url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let fileURL = item as? URL {
                    url = fileURL
                }
                guard let found = url else { return }
                DispatchQueue.main.async { self.add([found]) }
            }
        }
        return true
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Mailer.fileTypes.keys.sorted()
            .compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = "Add"
        if panel.runModal() == .OK {
            add(panel.urls)
        }
    }

    func add(_ urls: [URL]) {
        guard !isSending else { return }
        var skipped: [String] = []
        for url in urls {
            if !Mailer.canSend(url) {
                skipped.append(url.lastPathComponent)
                continue
            }
            if !files.contains(url) {
                files.append(url)
            }
        }
        if !skipped.isEmpty {
            status = StatusMessage(kind: .error,
                                   text: "\(skipped.joined(separator: ", ")) isn't an EPUB or PDF, so it was left out.")
        } else if status?.kind != .working {
            status = nil
        }
    }

    func remove(_ url: URL) {
        guard !isSending else { return }
        files.removeAll { $0 == url }
    }

    // MARK: Sending

    func send() {
        guard !isSending, !files.isEmpty else { return }
        guard isConfigured, let password = Keychain.password(account: gmailAddress) else {
            status = StatusMessage(kind: .error, text: "Finish setup first.")
            showingSetup = true
            return
        }
        let settings = MailSettings(gmailAddress: gmailAddress,
                                    appPassword: password,
                                    kindleAddress: kindleAddress)
        let queue = files
        isSending = true

        DispatchQueue.global(qos: .userInitiated).async {
            var sent = 0
            for (index, file) in queue.enumerated() {
                let label = queue.count == 1
                    ? "Sending \(file.lastPathComponent)…"
                    : "Sending \(index + 1) of \(queue.count): \(file.lastPathComponent)…"
                DispatchQueue.main.async {
                    self.status = StatusMessage(kind: .working, text: label)
                }
                do {
                    try Mailer.send(file: file, settings: settings)
                    sent += 1
                    DispatchQueue.main.async { self.files.removeAll { $0 == file } }
                } catch {
                    let reason = error.localizedDescription
                    let prefix = sent > 0 ? "Sent \(sent), then stopped. " : ""
                    DispatchQueue.main.async {
                        self.status = StatusMessage(kind: .error, text: prefix + reason)
                        self.isSending = false
                    }
                    return
                }
            }
            DispatchQueue.main.async {
                self.isSending = false
                self.status = StatusMessage(kind: .success, text: sent == 1
                    ? "Sent. It should be on your Kindle in a few minutes."
                    : "Sent \(sent) books. They should be on your Kindle in a few minutes.")
            }
        }
    }
}
