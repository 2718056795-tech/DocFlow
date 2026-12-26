import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import PDFKit

func tr(_ zh: String, _ en: String) -> String {
    Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true ? zh : en
}
struct Issue: LocalizedError {
    let errorDescription: String?
    init(_ zh: String, _ en: String) { errorDescription = tr(zh,en) }
    static let invalid = Issue("文件为空、格式不符或已损坏。","Empty, unsupported or damaged file.")
    static let write = Issue("无法验证输出，请检查可用空间。","Output verification failed. Check free space.")
}
extension URL {
    var stem: String { deletingPathExtension().lastPathComponent }
    var isPDF: Bool { pathExtension.lowercased() == "pdf" }
    var isPhoto: Bool { UTType(filenameExtension: pathExtension)?.conforms(to: .image) == true }
    func bytes() throws -> Int {
        let info = try resourceValues(forKeys: [.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true, let size = info.fileSize, size > 0 else { throw Issue.invalid }
        return size
    }
}
func sizeText(_ n: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .decimal) }

enum Disk {
    static let fm = FileManager.default
    static let root = URL.applicationSupportDirectory.appending(path: "Library")
    static let scratch = URL.temporaryDirectory.appending(path: "DocFlow")
    static func directory(_ location: URL) throws -> URL {
        var folder = location
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey:FileProtectionType.complete])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder
    }
    static func job() throws -> URL { try directory(scratch.appending(path: UUID().uuidString)) }
    static func clean(_ url: URL) { try? fm.removeItem(at: url) }
    static func safe(_ name: String) throws -> String {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.hasPrefix("."), value.utf8.count < 220,
              value.rangeOfCharacter(from: .controlCharacters.union(CharacterSet(charactersIn: "/:\\"))) == nil else {
            throw Issue("请输入有效文件名。","Enter a valid filename.")
        }
        return value
    }
    static func available(_ folder: URL, _ name: String, _ ext: String) throws -> URL {
        let base = try safe(name)
        var i = 1
        while true {
            let file = folder.appendingPathComponent(base + (i == 1 ? "" : " (\(i))") + (ext.isEmpty ? "" : "."+ext))
            if !fm.fileExists(atPath:file.path) { return file }
            i += 1
        }
    }
    static func imported(_ url: URL, into folder: URL) throws -> URL {
        guard url.isFileURL else { throw Issue.invalid }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let target = try available(folder,url.stem,url.pathExtension)
        var failure: NSError?
        var result: Result<URL,Error> = .failure(Issue.invalid)
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &failure) { source in
            result = Result {
                let n = try source.bytes()
                try fm.copyItem(at: source,to: target)
                guard try target.bytes() == n else { throw Issue.write }
                try fm.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:target.path)
                return target
            }
        }
        if let failure { throw failure }
        return try result.get()
    }
    static func verify(_ url: URL, pages: Int? = nil) throws {
        _ = try url.bytes()
        if url.isPDF {
            guard let pdf = CGPDFDocument(url as CFURL), pdf.isUnlocked, pdf.numberOfPages > 0,
                  pages == nil || pages == pdf.numberOfPages else { throw Issue.write }
            for i in 1...pdf.numberOfPages {
                try Task.checkCancellation()
                guard pdf.page(at:i) != nil else { throw Issue.write }
            }
        } else if url.isPhoto {
            _ = try Imaging.decode(url,edge:120)
        }
    }
}

// A whole batch becomes visible with one directory move.
struct Record: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var operation: String
    var names: [String]
    var folder: URL { Disk.root.appending(path:id.uuidString) }
    var files: [URL] { names.map { folder.appendingPathComponent($0) } }
}
actor Repository {
    static let shared = Repository()
    func records() throws -> [Record] {
        let folders = try Disk.fm.contentsOfDirectory(at:Disk.directory(Disk.root),includingPropertiesForKeys:nil)
        return folders.compactMap { f -> Record? in
            guard let data = try? Data(contentsOf:f.appending(path:".record")),
                  let item = try? JSONDecoder().decode(Record.self,from:data), item.id.uuidString == f.lastPathComponent else { return nil }
            return item
        }.sorted { $0.date > $1.date }
    }
    func publish(_ urls:[URL], name:String?, operation:String) throws -> Record {
        guard !urls.isEmpty else { throw Issue.invalid }
        _ = try Disk.directory(Disk.root)
        let tmp = try Disk.job()
        defer { Disk.clean(tmp) }
        var record = Record(operation:operation,names:[])
        for (i,url) in urls.enumerated() {
            try Task.checkCancellation()
            let base = name.map { $0 + (urls.count > 1 ? String(format:"-%03d",i+1) : "") } ?? url.stem
            let dst = try Disk.available(tmp,base,url.pathExtension)
            try Disk.fm.copyItem(at:url,to:dst)
            try Disk.fm.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:dst.path)
            guard try dst.bytes() == url.bytes() else { throw Issue.write }
            try Disk.verify(dst)
            record.names.append(dst.lastPathComponent)
        }
        try JSONEncoder().encode(record).write(to:tmp.appending(path:".record"),options:[.atomic,.completeFileProtection])
        try Task.checkCancellation()
        try Disk.fm.moveItem(at:tmp,to:record.folder)
        return record
    }
    func remove(_ record:Record) throws { try Disk.fm.removeItem(at:record.folder) }
    func clear() throws {
        if Disk.fm.fileExists(atPath:Disk.root.path) { try Disk.fm.removeItem(at:Disk.root) }
        Disk.clean(Disk.scratch)
    }
}

@MainActor @Observable final class Library {
    var records:[Record] = []
    var error:String?
    var selection: Launch?
    var viewing: Record?
    func reload() async {
        do { records = try await Repository.shared.records() }
        catch { self.error = error.localizedDescription }
    }
    func erase(_ record:Record?) {
        Task {
            do {
                if let record { try await Repository.shared.remove(record) }
                else { try await Repository.shared.clear() }
            } catch { self.error = error.localizedDescription }
            await reload()
        }
    }
}
struct Launch:Identifiable {
    let id = UUID()
    var tool:Tool
    var files:[URL] = []
    var scan = false
}
