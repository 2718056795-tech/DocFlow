#if STANDALONE
import Foundation
extension Repository {
    func receive() throws {
        guard let group = Disk.fm.containerURL(forSecurityApplicationGroupIdentifier:"group.tech.docflow.mobile") else { return }
        let folders = try Disk.fm.contentsOfDirectory(at:group,includingPropertiesForKeys:nil)
        for f in folders where f.lastPathComponent.hasPrefix("Inbox-") {
            let files = try Disk.fm.contentsOfDirectory(at:f,includingPropertiesForKeys:nil).sorted { $0.path < $1.path }
            _ = try publish(files,name:nil,operation:Tool.store.rawValue)
            try Disk.fm.removeItem(at:f)
        }
    }
}
#endif
