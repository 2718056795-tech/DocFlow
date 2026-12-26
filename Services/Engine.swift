import Foundation
import PDFKit
import UniformTypeIdentifiers
import UIKit

enum Tool:String, CaseIterable, Identifiable, Codable {
    case compose, compress, merge, split, png, jpg, extractText, searchable, ocr, rename, store, zip, unzip
    var id:String { rawValue }
    var info:(String,String,String) {
        switch self {
        case .compose: return ("图片转 PDF","Images to PDF","photo.stack")
        case .compress: return ("指定大小压缩","Compress PDF","arrow.down.right.and.arrow.up.left")
        case .merge: return ("合并 PDF","Merge PDFs","doc.on.doc")
        case .split: return ("逐页拆分","Split PDF","scissors")
        case .png: return ("PDF 转 PNG","PDF to PNG","photo")
        case .jpg: return ("PDF 转 JPG","PDF to JPG","photo.on.rectangle")
        case .extractText: return ("PDF 转文字","PDF to text","text.alignleft")
        case .searchable: return ("可搜索 PDF","Searchable PDF","doc.text.magnifyingglass")
        case .ocr: return ("图片识字","Image to text","text.viewfinder")
        case .rename: return ("批量重命名","Batch rename","character.cursor.ibeam")
        case .zip: return ("压缩为 ZIP","Create ZIP","archivebox")
        case .unzip: return ("解压 ZIP","Extract ZIP","doc.zipper")
        case .store: return ("导入文件","Import files","folder.badge.plus")
        }
    }
    var name:String { tr(info.0,info.1) }
    var symbol:String { info.2 }
    var types:[UTType] {
        switch self {
        case .compose,.ocr: return [.image]
        case .store,.rename,.zip: return [.data]
        case .unzip: return [.zip]
        default: return [.pdf]
        }
    }
    var acceptsPhotos:Bool { types.contains(.image) || types.contains(.data) }
    var group:String {
        switch self {
        case .compose,.png,.jpg,.extractText: return tr("PDF 转换","Convert PDF")
        case .searchable,.ocr: return tr("文字识别","Recognize text")
        case .store,.rename,.zip,.unzip: return tr("文件管理","Manage files")
        default: return tr("PDF 编辑","Edit PDF")
        }
    }
}
struct Step:Codable, Identifiable {
    var id = UUID()
    var tool:Tool
    var paper:Paper = .a4
    var horizontal = false
    var target = 0
    var text = ""
    var outputName:String { tool.name }
}
protocol ProcessingNode {
    var tool:Tool { get }
    func run(_ files:[URL],in folder:URL,progress:Progress) async throws -> Product
}
extension Step: ProcessingNode {
    func run(_ files:[URL],in folder:URL,progress:Progress) async throws -> Product {
        try PDFProcessor.check(progress)
        guard !files.isEmpty else { throw Issue.invalid }
        switch tool {
        case .zip,.unzip:
            return Product(files:try ArchiveEngine.run(files,into:folder,extract:tool == .unzip,progress:progress))
        case .store,.rename:
            for file in files { try Disk.verify(file) }
            return Product(files:files)
        case .compose:
            return try Imaging.compose(files,paper:paper,horizontal:horizontal,target:target,folder:folder,progress:progress)
        case .ocr:
            var body = [String]()
            progress.totalUnitCount = Int64(files.count)
            for file in files {
                try PDFProcessor.check(progress)
                let lines = try autoreleasepool { () throws -> [String] in
                    guard let image = try Imaging.decode(file,edge:3000).cgImage else { throw Issue.invalid }
                    return try PDFPageText.recognize(image).map(\.text)
                }
                guard !lines.isEmpty else { throw PDFProcessor.Failure.noText }
                body.append(lines.joined(separator:"\n"))
                progress.completedUnitCount += 1
            }
            let url = folder.appending(path:"OCR.txt")
            try body.joined(separator:"\n\n").write(to:url,atomically:true,encoding:.utf8)
            return Product(files:[url])
        default:
            var output = [URL]()
            var leaves = [PDFLeaf]()
            var before = 0, after = 0
            for file in files {
                let pages = try PDFProcessor.inspect(file,name:file.lastPathComponent)
                if tool == .merge {
                    guard pages.count <= PDFBook.limit - leaves.count else { throw PDFProcessor.Failure.limit }
                    leaves += pages
                    continue
                }
                let part = try Disk.directory(folder.appending(path:UUID().uuidString))
                let mode:PDFOutput
                switch tool {
                case .split: mode = .split
                case .png,.jpg: mode = .images
                case .extractText: mode = .text
                case .searchable: mode = .searchable
                case .compress: mode = .compressed
                default: throw Issue.invalid
                }
                let results = try PDFProcessor.export(pages,as:mode,to:part,progress:progress)
                if tool == .jpg {
                    for png in results {
                        try PDFProcessor.check(progress)
                        try autoreleasepool {
                            let url = png.deletingPathExtension().appendingPathExtension("jpg")
                            guard let bytes = try Imaging.decode(png,edge:2400).jpegData(compressionQuality:0.9) else { throw Issue.write }
                            try bytes.write(to:url)
                            output.append(url)
                        }
                    }
                } else { output += results }
                before += try file.bytes()
                for url in results { after += try url.bytes() }
            }
            if tool == .merge { output = try PDFProcessor.export(leaves,as:.combined,to:folder,progress:progress) }
            if tool == .compress {
                return Product(files:output,baseline:files.count == 1 ? files[0] : nil,before:before,after:after,target:target)
            }
            return Product(files:output)
        }
    }
}
