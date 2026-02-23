import Foundation

enum DownloadError: LocalizedError {
    case ytdlpNotFound
    case searchFailed(String)
    case downloadFailed(Int32)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .ytdlpNotFound:
            return "yt-dlp not found. Install it with: brew install yt-dlp"
        case .searchFailed(let msg):
            return "Search failed: \(msg)"
        case .downloadFailed(let code):
            return "Download failed (exit code \(code))"
        case .cancelled:
            return "Download cancelled"
        }
    }
}

class DownloadManager {
    private weak var appState: AppState?
    private var currentProcess: Process?

    init(appState: AppState) {
        self.appState = appState
    }

    var ytDlpPath: String {
        appState?.ytDlpPath ?? ""
    }

    var isAvailable: Bool {
        !ytDlpPath.isEmpty
    }

    func searchTrack(query: String) async throws -> (title: String, url: String) {
        guard isAvailable else { throw DownloadError.ytdlpNotFound }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ytDlpPath)
        process.arguments = [
            "ytsearch1:\(query)",
            "--print", "title",
            "--print", "webpage_url",
            "--no-download",
            "--no-warnings"
        ]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errStr = String(data: errData, encoding: .utf8) ?? "Unknown error"
            throw DownloadError.searchFailed(errStr)
        }

        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lines = output.components(separatedBy: "\n")

        guard lines.count >= 2 else {
            throw DownloadError.searchFailed("No results found")
        }

        return (title: lines[0], url: lines[1])
    }

    func downloadTrack(url: String, outputPath: String, onProgress: @escaping (Double, String) -> Void) async throws {
        guard isAvailable else { throw DownloadError.ytdlpNotFound }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ytDlpPath)
        process.arguments = [
            "-x", "--audio-format", "mp3",
            "--audio-quality", "0",
            "-o", outputPath,
            "--newline",
            "--no-warnings",
            url
        ]

        let stderrPipe = Pipe()
        process.standardOutput = Pipe() // discard stdout
        process.standardError = stderrPipe

        currentProcess = process

        // Read progress asynchronously
        let progressTask = Task {
            let handle = stderrPipe.fileHandleForReading
            while true {
                let data = handle.availableData
                if data.isEmpty { break }
                if let line = String(data: data, encoding: .utf8) {
                    for part in line.components(separatedBy: "\n") {
                        if let pct = parseProgress(part) {
                            await MainActor.run {
                                onProgress(pct, part)
                            }
                        }
                    }
                }
            }
        }

        try process.run()
        process.waitUntilExit()
        progressTask.cancel()
        currentProcess = nil

        if process.terminationStatus != 0 {
            throw DownloadError.downloadFailed(process.terminationStatus)
        }
    }

    func cancel() {
        currentProcess?.terminate()
        currentProcess = nil
    }

    private func parseProgress(_ line: String) -> Double? {
        guard line.contains("[download]") else { return nil }
        guard let range = line.range(of: #"(\d+\.?\d*)%"#, options: .regularExpression) else { return nil }
        let pctStr = String(line[range]).replacingOccurrences(of: "%", with: "")
        return Double(pctStr).map { $0 / 100.0 }
    }
}
