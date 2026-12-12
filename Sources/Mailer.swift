import Foundation

/// The three things needed to send a book.
struct MailSettings {
    let gmailAddress: String
    let appPassword: String
    let kindleAddress: String
}

enum MailError: LocalizedError {
    case unsupported(String)
    case unreadable(String)
    case tooLarge(String, Int)
    case signInRejected
    case noConnection
    case timedOut
    case other(String)

    var errorDescription: String? {
        switch self {
        case .unsupported(let name):
            return "\(name) isn't an EPUB or PDF."
        case .unreadable(let name):
            return "Couldn't open \(name)."
        case .tooLarge(let name, let megabytes):
            return "\(name) is \(megabytes) MB. Gmail only sends files up to 25 MB."
        case .signInRejected:
            return "Gmail didn't accept the sign-in. Check your Gmail address and app password in Setup (your regular Gmail password won't work)."
        case .noConnection:
            return "Couldn't reach Gmail. Check your internet connection and try again."
        case .timedOut:
            return "Gmail took too long to answer. Try again in a moment."
        case .other(let detail):
            return "Sending failed: \(detail)"
        }
    }
}

/// Sends mail through Gmail's SMTP server with the curl that ships with macOS,
/// so the app needs no mail library of its own.
enum Mailer {
    /// Gmail's limit for personal accounts is 25 MB of attachments.
    static let maxAttachmentBytes = 25 * 1_000_000
    static let smtpURL = "smtps://smtp.gmail.com:465"
    static let curlPath = "/usr/bin/curl"
    static let appName = "Kindle Drop"

    /// File types Amazon's Send to Kindle accepts by email, with their MIME types.
    /// The app only mentions EPUB and PDF, but takes all of these.
    static let fileTypes: [String: String] = [
        "epub": "application/epub+zip",
        "pdf": "application/pdf",
        "txt": "text/plain",
        "rtf": "application/rtf",
        "html": "text/html",
        "htm": "text/html",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "png": "image/png",
        "gif": "image/gif",
        "bmp": "image/bmp",
    ]

    static func canSend(_ url: URL) -> Bool {
        return fileTypes[url.pathExtension.lowercased()] != nil
    }

    static func mimeType(forFileName name: String) -> String {
        let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
        return fileTypes[ext] ?? "application/octet-stream"
    }

    // MARK: Sending

    static func send(file: URL, settings: MailSettings) throws {
        let name = file.lastPathComponent
        guard canSend(file) else { throw MailError.unsupported(name) }

        let fileData: Data
        do {
            fileData = try Data(contentsOf: file)
        } catch {
            throw MailError.unreadable(name)
        }
        if fileData.count > maxAttachmentBytes {
            let megabytes = Int((Double(fileData.count) / 1_000_000).rounded(.up))
            throw MailError.tooLarge(name, megabytes)
        }

        let message = buildMessage(from: settings.gmailAddress,
                                   to: settings.kindleAddress,
                                   fileName: name,
                                   fileData: fileData)
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("kindledrop-\(UUID().uuidString).eml")
        do {
            try message.write(to: temp, options: .atomic)
        } catch {
            throw MailError.other("couldn't prepare the email (\(error.localizedDescription)).")
        }
        defer { try? FileManager.default.removeItem(at: temp) }

        try runCurl(arguments: baseArguments(maxSeconds: 900) + [
            "--mail-from", settings.gmailAddress,
            "--mail-rcpt", settings.kindleAddress,
            "--upload-file", temp.path,
        ], user: "\(settings.gmailAddress):\(settings.appPassword)")
    }

    /// Signs in to Gmail and sends nothing, to check the address and app password.
    static func checkSignIn(gmailAddress: String, appPassword: String) throws {
        try runCurl(arguments: baseArguments(maxSeconds: 60) + ["--request", "NOOP"],
                    user: "\(gmailAddress):\(appPassword)")
    }

    private static func baseArguments(maxSeconds: Int) -> [String] {
        return [
            "--silent", "--show-error",
            "--ssl-reqd",
            "--connect-timeout", "20",
            "--max-time", String(maxSeconds),
            "--url", smtpURL,
        ]
    }

    /// Runs curl. The Gmail login goes in on curl's standard input as a config
    /// line, so the app password never shows up in the list of running processes.
    private static func runCurl(arguments: [String], user: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: curlPath)
        process.arguments = ["--config", "-"] + arguments

        let input = Pipe()
        let errors = Pipe()
        process.standardInput = input
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            throw MailError.other("couldn't start curl (\(error.localizedDescription)).")
        }

        let config = "user = \"\(escapeForCurlConfig(user))\"\n"
        // The throwing versions, so a closed pipe can't crash the app.
        try? input.fileHandleForWriting.write(contentsOf: Data(config.utf8))
        try? input.fileHandleForWriting.close()

        let errorData = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let status = process.terminationStatus
        if status == 0 { return }

        let detail = String(data: errorData, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "curl: ", with: "") ?? ""
        switch status {
        case 67:
            throw MailError.signInRejected
        case 6, 7:
            throw MailError.noConnection
        case 28:
            throw MailError.timedOut
        default:
            throw MailError.other(detail.isEmpty ? "error \(status)." : detail)
        }
    }

    static func escapeForCurlConfig(_ text: String) -> String {
        return text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
    }

    // MARK: Building the email

    static func buildMessage(from: String, to: String, fileName: String, fileData: Data,
                             date: Date = Date()) -> Data {
        let boundary = "KindleDrop-\(UUID().uuidString)"
        let cleanName = fileName
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        let title = URL(fileURLWithPath: cleanName).deletingPathExtension().lastPathComponent

        var head = ""
        head += "From: \(headerSafe(from))\r\n"
        head += "To: \(headerSafe(to))\r\n"
        head += "Subject: \(encodeHeaderText(title))\r\n"
        head += "Date: \(rfc5322Date(date))\r\n"
        head += "Message-ID: <\(UUID().uuidString)@kindledrop.local>\r\n"
        head += "MIME-Version: 1.0\r\n"
        head += "Content-Type: multipart/mixed; boundary=\"\(boundary)\"\r\n"
        head += "\r\n"
        head += "--\(boundary)\r\n"
        head += "Content-Type: text/plain; charset=utf-8\r\n"
        head += "Content-Transfer-Encoding: 7bit\r\n"
        head += "\r\n"
        head += "Sent with \(appName).\r\n"
        head += "\r\n"
        head += "--\(boundary)\r\n"
        head += "Content-Type: \(mimeType(forFileName: cleanName)); name=\"\(encodeHeaderText(cleanName, quoted: true))\"\r\n"
        head += "Content-Disposition: attachment; \(filenameParameters(cleanName))\r\n"
        head += "Content-Transfer-Encoding: base64\r\n"
        head += "\r\n"

        var data = Data(head.utf8)
        data.append(fileData.base64EncodedData(options: [.lineLength76Characters,
                                                         .endLineWithCarriageReturn,
                                                         .endLineWithLineFeed]))
        data.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return data
    }

    private static func headerSafe(_ text: String) -> String {
        return text.components(separatedBy: CharacterSet.newlines).joined()
            .trimmingCharacters(in: .whitespaces)
    }

    private static func isPlainASCII(_ text: String) -> Bool {
        return text.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value < 0x7F }
    }

    /// Leaves plain text alone and turns anything else into UTF-8 encoded words
    /// (RFC 2047), split so each word stays short.
    static func encodeHeaderText(_ text: String, quoted: Bool = false) -> String {
        if isPlainASCII(text) {
            let safe = quoted ? text.replacingOccurrences(of: "\"", with: "'")
                                    .replacingOccurrences(of: "\\", with: "_") : text
            return String(safe.prefix(900))
        }
        var words: [String] = []
        var chunk = ""
        for character in text {
            let candidate = chunk + String(character)
            if candidate.utf8.count > 45 && !chunk.isEmpty {
                words.append(encodedWord(chunk))
                chunk = String(character)
            } else {
                chunk = candidate
            }
        }
        if !chunk.isEmpty { words.append(encodedWord(chunk)) }
        // Folded onto short lines; mail readers join the pieces back together.
        return words.joined(separator: "\r\n ")
    }

    private static func encodedWord(_ text: String) -> String {
        return "=?UTF-8?B?\(Data(text.utf8).base64EncodedString())?="
    }

    /// The file's name for the attachment, written the way Gmail itself writes
    /// names with accents or other non-English letters.
    static func filenameParameters(_ name: String) -> String {
        return "filename=\"\(encodeHeaderText(name, quoted: true))\""
    }

    static func rfc5322Date(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return formatter.string(from: date)
    }
}
