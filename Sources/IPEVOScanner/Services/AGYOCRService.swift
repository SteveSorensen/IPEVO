import Foundation

public enum AGYOCRError: LocalizedError {
    case executableNotFound(String)
    case noPages
    case processFailed(Int32, String)
    case emptyOutput
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .executableNotFound(let path):
            return "Could not find `agy` executable at \(path). Check Settings → OCR & Output."
        case .noPages:
            return "No captured pages to process."
        case .processFailed(let code, let stderr):
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return detail.isEmpty
                ? "`agy` exited with status \(code)."
                : "`agy` failed (status \(code)): \(detail)"
        case .emptyOutput:
            return "`agy` returned empty output."
        case .cancelled:
            return "OCR was cancelled."
        }
    }
}

public final class AGYOCRService {
    private var activeProcess: Process?
    private let processLock = NSLock()

    public init() {}

    public func cancel() {
        processLock.lock()
        activeProcess?.terminate()
        processLock.unlock()
    }

    public func resolveAgyPath(configuredPath: String) -> String? {
        let fm = FileManager.default
        let candidates = [
            configuredPath,
            (NSHomeDirectory() as NSString).appendingPathComponent(".local/bin/agy"),
            "/Users/Steve/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy"
        ]
        for candidate in candidates where !candidate.isEmpty {
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    public func runOCR(
        pages: [CapturedPage],
        sessionDir: URL,
        userTitle: String,
        settings: AppSettings
    ) async throws -> OCRResult {
        guard !pages.isEmpty else { throw AGYOCRError.noPages }
        guard let agyExecutable = resolveAgyPath(configuredPath: settings.agyPath) else {
            throw AGYOCRError.executableNotFound(settings.agyPath)
        }

        let startedAt = Date()
        let prompt = buildPrompt(
            pages: pages,
            userTitle: userTitle,
            instruction: settings.effectiveOCRInstruction
        )

        var arguments = [
            "-p", prompt,
            "--add-dir", sessionDir.path,
            "--dangerously-skip-permissions",
            "--disable-slash-commands",
            "--output-format", "text",
            "--print-timeout", "300s"
        ]
        let model = settings.agyModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !model.isEmpty {
            arguments.append(contentsOf: ["--model", model])
        }

        let (exitCode, stdoutText, stderrText) = try await runProcess(
            executablePath: agyExecutable,
            arguments: arguments,
            workingDirectory: sessionDir
        )

        if Task.isCancelled {
            throw AGYOCRError.cancelled
        }

        guard exitCode == 0 else {
            throw AGYOCRError.processFailed(exitCode, stderrText)
        }

        var cleaned = Self.stripMarkdownFences(stdoutText)
        guard !cleaned.isEmpty else {
            throw AGYOCRError.emptyOutput
        }

        let dateString = Self.todayDateString()
        let parsedTitle = Self.parseFrontmatterTitle(cleaned)
        let trimmedUserTitle = userTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = !trimmedUserTitle.isEmpty
            ? trimmedUserTitle
            : (parsedTitle ?? "Scanned Document")

        cleaned = Self.ensureFrontmatter(
            markdown: cleaned,
            title: finalTitle,
            date: dateString,
            pageCount: pages.count
        )

        let outputDir = URL(fileURLWithPath: settings.outputDirectoryPath, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let fileURL = Self.uniqueOutputURL(
            in: outputDir,
            dateString: dateString,
            title: finalTitle
        )
        try Data(cleaned.utf8).write(to: fileURL, options: .atomic)

        return OCRResult(
            markdown: cleaned,
            title: finalTitle,
            savedFileURL: fileURL,
            pageCount: pages.count,
            durationSeconds: Date().timeIntervalSince(startedAt)
        )
    }

    public func testAgyConnection(configuredPath: String) async -> (Bool, String) {
        guard let path = resolveAgyPath(configuredPath: configuredPath) else {
            return (false, "Executable not found at \(configuredPath)")
        }
        do {
            let (code, stdout, stderr) = try await runProcess(
                executablePath: path,
                arguments: ["--help"],
                workingDirectory: URL(fileURLWithPath: "/tmp")
            )
            if code == 0 {
                return (true, "Connected (\(path))")
            } else {
                return (false, "Exit \(code): \(stderr.isEmpty ? stdout : stderr)")
            }
        } catch {
            return (false, error.localizedDescription)
        }
    }

    public func fetchAvailableModels(configuredPath: String) async -> [String] {
        guard let path = resolveAgyPath(configuredPath: configuredPath) else { return [] }
        do {
            let (code, stdout, _) = try await runProcess(
                executablePath: path,
                arguments: ["models"],
                workingDirectory: URL(fileURLWithPath: "/tmp")
            )
            guard code == 0 else { return [] }
            return stdout
                .components(separatedBy: .newlines)
                .compactMap { line -> String? in
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty,
                          !trimmed.lowercased().hasPrefix("fetching"),
                          let firstCol = trimmed.split(whereSeparator: { $0 == "\t" || $0 == " " }).first else {
                        return nil
                    }
                    return String(firstCol)
                }
        } catch {
            return []
        }
    }

    private func buildPrompt(pages: [CapturedPage], userTitle: String, instruction: String) -> String {
        let today = Self.todayDateString()
        let pageList = pages.enumerated().map { idx, page in
            "Page \(idx + 1): \(page.fileURL.path)"
        }.joined(separator: "\n")

        let titleNote = userTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Infer a concise, descriptive document title (3-6 words) from the content."
            : "Use this exact document title: \"\(userTitle.trimmingCharacters(in: .whitespacesAndNewlines))\"."

        let pageBreakNote = pages.count > 1
            ? "Separate each page with a horizontal rule `---` and an HTML comment `<!-- Page N -->`."
            : "This is a single-page scan."

        return """
        You are transcribing scanned document/notebook page images into clean Markdown.
        First, read EVERY image file listed below in exact page order using your file-reading tool:
        \(pageList)

        Instructions:
        - \(instruction)
        - \(titleNote)
        - \(pageBreakNote)
        - Format headings, bullet/numbered lists, `- [ ]` / `- [x]` checkboxes, and Markdown tables cleanly.
        - Describe sketches or diagrams inline as `*[Diagram: ...]*`.
        - Mark genuinely unreadable words as `[illegible]`.
        - Output ONLY the final Markdown document — no introductory or closing commentary, and do NOT wrap the entire response in triple backticks.
        - Begin your output with this exact YAML frontmatter block:
        ---
        title: "<document title>"
        date: \(today)
        pages: \(pages.count)
        source: "IPEVO Point 2 View"
        ---
        """
    }

    private func runProcess(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL
    ) async throws -> (Int32, String, String) {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments
                process.currentDirectoryURL = workingDirectory

                var env = ProcessInfo.processInfo.environment
                let extraPaths = "/Users/Steve/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
                if let existing = env["PATH"], !existing.isEmpty {
                    env["PATH"] = "\(extraPaths):\(existing)"
                } else {
                    env["PATH"] = extraPaths
                }
                if env["HOME"] == nil {
                    env["HOME"] = NSHomeDirectory()
                }
                if env["LANG"] == nil {
                    env["LANG"] = "en_US.UTF-8"
                }
                process.environment = env

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                final class LockedBuffer: @unchecked Sendable {
                    private let lock = NSLock()
                    private var data = Data()
                    func append(_ chunk: Data) {
                        guard !chunk.isEmpty else { return }
                        lock.lock()
                        data.append(chunk)
                        lock.unlock()
                    }
                    func readUTF8() -> String {
                        lock.lock()
                        let result = String(data: data, encoding: .utf8) ?? ""
                        lock.unlock()
                        return result
                    }
                }

                let stdoutBuffer = LockedBuffer()
                let stderrBuffer = LockedBuffer()

                stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
                    stdoutBuffer.append(handle.availableData)
                }
                stderrPipe.fileHandleForReading.readabilityHandler = { handle in
                    stderrBuffer.append(handle.availableData)
                }

                process.terminationHandler = { [weak self] proc in
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil

                    stdoutBuffer.append(stdoutPipe.fileHandleForReading.readDataToEndOfFile())
                    stderrBuffer.append(stderrPipe.fileHandleForReading.readDataToEndOfFile())
                    let outStr = stdoutBuffer.readUTF8()
                    let errStr = stderrBuffer.readUTF8()

                    self?.processLock.lock()
                    self?.activeProcess = nil
                    self?.processLock.unlock()

                    continuation.resume(returning: (proc.terminationStatus, outStr, errStr))
                }

                self.processLock.lock()
                self.activeProcess = process
                self.processLock.unlock()

                do {
                    try process.run()
                } catch {
                    self.processLock.lock()
                    self.activeProcess = nil
                    self.processLock.unlock()
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            self.cancel()
        }
    }

    // MARK: - Formatting & Filename Helpers

    public static func todayDateString(date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    public static func stripMarkdownFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```markdown") {
            text = String(text.dropFirst("```markdown".count))
        } else if text.hasPrefix("```md") {
            text = String(text.dropFirst("```md".count))
        } else if text.hasPrefix("```") {
            text = String(text.dropFirst("```".count))
        }
        if text.hasSuffix("```") {
            text = String(text.dropLast("```".count))
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func parseFrontmatterTitle(_ markdown: String) -> String? {
        let lines = markdown.components(separatedBy: .newlines)
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "---" { break }
            if trimmed.lowercased().hasPrefix("title:") {
                let rawValue = trimmed.dropFirst("title:".count)
                    .trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                return rawValue.isEmpty ? nil : rawValue
            }
        }
        return nil
    }

    public static func ensureFrontmatter(
        markdown: String,
        title: String,
        date: String,
        pageCount: Int
    ) -> String {
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("---") {
            return trimmed + "\n"
        }
        let escapedTitle = title.replacingOccurrences(of: "\"", with: "\\\"")
        return """
        ---
        title: "\(escapedTitle)"
        date: \(date)
        pages: \(pageCount)
        source: "IPEVO Point 2 View"
        ---

        \(trimmed)
        """
    }

    public static func sanitizeFilename(_ title: String, maxLength: Int = 60) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let filtered = title.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(filtered)
            .replacingOccurrences(of: " ", with: "-")
            .components(separatedBy: "-")
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        let clipped = String(collapsed.prefix(maxLength)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return clipped.isEmpty ? "Scanned-Document" : clipped
    }

    public static func uniqueOutputURL(
        in directory: URL,
        dateString: String,
        title: String,
        fileManager: FileManager = .default
    ) -> URL {
        let base = "\(dateString)-\(sanitizeFilename(title))"
        var candidate = directory.appendingPathComponent("\(base).md")
        var counter = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(base)-\(counter).md")
            counter += 1
        }
        return candidate
    }
}
