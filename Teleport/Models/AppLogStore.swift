import Foundation

final class AppLogStore {
    static let shared = AppLogStore()

    let fileURL: URL

    private let fileManager = FileManager.default
    private let maxStoredLines = 1_000
    private let maxFileBytes = 512 * 1_024

    private init() {
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let directoryURL = baseURL.appendingPathComponent("Teleport", isDirectory: true)
        try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        fileURL = directoryURL.appendingPathComponent("Teleport.log")
    }

    func recentLines(limit: Int) -> [String] {
        guard let contents = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return []
        }

        return Array(contents.split(separator: "\n", omittingEmptySubsequences: false).suffix(limit).map(String.init))
    }

    func append(_ line: String) {
        rotateIfNeeded()

        guard let data = "\(line)\n".data(using: .utf8) else {
            return
        }

        if !fileManager.fileExists(atPath: fileURL.path) {
            fileManager.createFile(atPath: fileURL.path, contents: nil)
        }

        guard let handle = try? FileHandle(forWritingTo: fileURL) else {
            return
        }

        defer {
            try? handle.close()
        }

        do {
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            return
        }
    }

    private func rotateIfNeeded() {
        guard
            let attributes = try? fileManager.attributesOfItem(atPath: fileURL.path),
            let size = attributes[.size] as? NSNumber,
            size.intValue > maxFileBytes,
            let contents = try? String(contentsOf: fileURL, encoding: .utf8)
        else {
            return
        }

        let trimmed = contents
            .split(separator: "\n", omittingEmptySubsequences: false)
            .suffix(maxStoredLines)
            .joined(separator: "\n")
        try? "\(trimmed)\n".write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
