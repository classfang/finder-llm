import CryptoKit
import Foundation

struct Selection: Codable, Hashable {
    let path: String
    let seconds: Int
    let nanoseconds: Int
    let size: Int64
    let inode: UInt64
    let device: Int32

    init?(path: String) {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        self.path = path
        seconds = info.st_mtimespec.tv_sec
        nanoseconds = info.st_mtimespec.tv_nsec
        size = info.st_size
        inode = info.st_ino
        device = info.st_dev
    }
}

struct SummaryStore {
    private struct Record: Codable {
        let file: Selection
        let summary: String
    }

    let directory: URL

    init(directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("FinderLLM/Summaries", isDirectory: true)) {
        self.directory = directory
    }

    private func url(for file: Selection) -> URL {
        let digest = SHA256.hash(data: Data(file.path.utf8))
        return directory.appendingPathComponent(digest.map { String(format: "%02x", $0) }.joined() + ".json")
    }

    func summary(for file: Selection) -> String? {
        guard let data = try? Data(contentsOf: url(for: file)),
              let record = try? JSONDecoder().decode(Record.self, from: data),
              record.file == file else { return nil }
        return record.summary
    }

    func save(_ summary: String, for file: Selection) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let data = try JSONEncoder().encode(Record(file: file, summary: summary))
        try data.write(to: url(for: file), options: .atomic)
    }
}
