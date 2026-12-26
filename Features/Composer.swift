import UniformTypeIdentifiers
import ImageIO
import PhotosUI
import SwiftUI
import VisionKit
import PDFKit

@MainActor @Observable final class Session {
    var files:[URL] = []
    var preview:Product?
    var failure:String?
    var progress = Progress(totalUnitCount:1)
    var work:Task<Void,Never>?
    var folders:[URL] = []
    func start(_ operation:@escaping (URL,Progress) async throws -> Void) {
        guard work == nil else { return }
        progress = Progress(totalUnitCount:1)
        work = Task {
            defer { work = nil }
            do {
                let folder = try Disk.job()
                folders.append(folder)
                try await operation(folder,progress)
            } catch is CancellationError {} catch { failure = error.localizedDescription }
        }
    }
    func load(_ urls:[URL]) {
        start { folder,_ in
            let imported = try await Self.copy(urls,folder)
            self.files += imported
        }
    }
    nonisolated static func copy(_ urls:[URL],_ folder:URL) async throws -> [URL] {
        try urls.map { url in
            try Task.checkCancellation()
            return try Disk.imported(url,into:folder)
        }
    }
    func finish() {
        work?.cancel()
        progress.cancel()
        let paths = folders, pending = work
        Task.detached {
            await pending?.value
            for path in paths { Disk.clean(path) }
        }
    }
    func loadPhotos(_ items:[PhotosPickerItem]) {
        start { folder,progress in
            self.files += try await Self.photos(items,folder,progress)
        }
    }
    nonisolated static func photos(_ items:[PhotosPickerItem],_ folder:URL,_ progress:Progress) async throws -> [URL] {
        var result = [URL]()
        progress.totalUnitCount = Int64(items.count)
        for (index,item) in items.enumerated() {
            try Task.checkCancellation()
            guard let data = try await item.loadTransferable(type:Data.self),
                  let src = CGImageSourceCreateWithData(data as CFData,nil),
                  let uti = CGImageSourceGetType(src), let ext = UTType(uti as String)?.preferredFilenameExtension else { throw Issue.invalid }
            let url = folder.appending(path:"Photo \(index+1).\(ext)")
            try data.write(to:url,options:.completeFileProtection)
            result.append(url)
            progress.completedUnitCount += 1
        }
        return result
    }
}
struct Composer:View {
    let launch:Launch
    @State var session = Session()
    @State var step:Step
    @State var browsing = false
    @State var scanning = false
    @State var picked = [PhotosPickerItem]()
    @State var custom = "1500"
    @State var showOutput = false
    @Environment(Library.self) var library
    @Environment(\.dismiss) var dismiss
    init(launch:Launch) {
        self.launch = launch
        _step = State(initialValue:Step(tool:launch.tool,target:launch.tool == .compress ? 2000000 : 0))
    }
    var tool:Tool { step.tool }
    var target:Int {
        if step.target >= 0 { return step.target }
        guard let n = Int(custom), (1...1000000).contains(n) else { return -1 }
        return n*1000
    }
    var body:some View {
        @Bindable var session = session
        NavigationStack {
            List {
                input
                options
                if !session.files.isEmpty {
                    Section {
                        ForEach(session.files,id:\.self) { url in
                            HStack {
                                Thumbnail(url:url)
                                Text(url.lastPathComponent).lineLimit(2).truncationMode(.middle)
                                Spacer()
                                if url != session.files.first {
                                    Button {
                                        if let index = session.files.firstIndex(of:url),index>0 { session.files.swapAt(index,index-1) }
                                    } label: { Image(systemName:"arrow.up").frame(width:36,height:44) }
                                    .buttonStyle(.borderless).accessibilityLabel(tr("上移","Move up")).accessibilityIdentifier("up")
                                }
                            }
                        }.onMove { session.files.move(fromOffsets:$0,toOffset:$1) }
                        .onDelete { session.files.remove(atOffsets:$0) }
                    } header: {
                        HStack { Text(tr("顺序","Order") + " · \(session.files.count)"); Spacer(); EditButton() }
                    }
                }
            }.disabled(session.work != nil)
            .navigationTitle(tool.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(tr("关闭","Close")) { dismiss() }.disabled(session.work != nil)
                }
            }
            .safeAreaInset(edge:.bottom) { bottom }
            .fileImporter(isPresented:$browsing,allowedContentTypes:tool.types,allowsMultipleSelection:true) { result in
                do { session.load(try result.get()) } catch { session.failure = error.localizedDescription }
            }
            .fullScreenCover(isPresented:$scanning) {
                Camera { result in
                    scanning = false
                    switch result {
                    case .success(let scan):
                        session.start { folder,p in session.files += try await Camera.write(scan,folder,p) }
                    case .failure(let e): if !(e is CancellationError) { session.failure = e.localizedDescription }
                    }
                }.ignoresSafeArea()
            }
            .onChange(of:picked) { _,items in
                if !items.isEmpty { session.loadPhotos(items); picked = [] }
            }
            .navigationDestination(isPresented:$showOutput) {
                if let preview = session.preview {
                    Preview(product:preview,commit:{ name in
                        let record = try await Repository.shared.publish(preview.files,name:name,operation:tool.rawValue)
                        await library.reload()
                        return record
                    },name:tool == .store ? "" : tool == .rename ? "DocFlow" : tool.name)
                    .toolbar { Button(tr("完成","Done")) { dismiss() }.accessibilityIdentifier("done") }
                }
            }
            .problem($session.failure)
        }
        .interactiveDismissDisabled(session.work != nil)
        .onDisappear { session.finish() }
        .task {
            if launch.scan { scanning = true }
            if !launch.files.isEmpty { session.load(launch.files) }
            #if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-fixture"),tool == .compose {
                session.start { folder,_ in
                    session.files = try (1...2).map { n in
                        let url = folder.appending(path:"Page \(n).png")
                        let img = Imaging.canvas(CGSize(width:n == 1 ? 720:980,height:920)) { _ in
                            ("DocFlow  /  \(n)\n\n文档扫描 · Invoice\n¥ 128.50" as NSString).draw(at:CGPoint(x:55,y:90),
                              withAttributes:[.font:UIFont.systemFont(ofSize:40),.foregroundColor:UIColor.black])
                        }
                        try img.pngData()!.write(to:url)
                        return url
                    }
                }
            }
            #endif
        }
    }
    var input:some View {
        Section {
            if tool.acceptsPhotos {
                PhotosPicker(selection:$picked,selectionBehavior:.ordered,matching:.images) {
                    Label(tr("选择照片","Choose photos"),systemImage:"photo.on.rectangle")
                }
                if VNDocumentCameraViewController.isSupported {
                    Button { scanning = true } label: { Label(tr("扫描文稿","Scan documents"),systemImage:"doc.viewfinder") }
                }
            }
            Button { browsing = true } label: { Label(tr("浏览文件","Browse files"),systemImage:"folder") }
        }
    }
    @ViewBuilder var options:some View {
        if tool == .compose {
            Section(tr("页面","Page")) {
                Picker(tr("尺寸","Size"),selection:$step.paper) {
                    ForEach(Paper.allCases,id:\.self) { Text($0.label).tag($0) }
                }
                if step.paper != .fit { Toggle(tr("横向","Landscape"),isOn:$step.horizontal) }
            }
        }
        if tool == .compose || tool == .compress {
            Section {
                Picker(tr("目标大小","Target size"),selection:$step.target) {
                    if tool == .compose { Text(tr("原始画质优先","High quality")).tag(0) }
                    ForEach([100,200,500,1000,2000,5000,10000],id:\.self) { kb in
                        Text(kb < 1000 ? "\(kb) KB" : "\(kb/1000) MB").tag(kb*1000)
                    }
                    Text(tr("自定义","Custom")).tag(-1)
                }.accessibilityIdentifier("target")
                if step.target == -1 { HStack { TextField("KB",text:$custom).keyboardType(.numberPad);Text("KB") } }
            } footer: {
                if tool == .compress { Text(tr("优先保留原文字层与矢量。目标按文件计算。","Preserves text and vectors first. Target per file.")) }
            }
        }
    }
    @ViewBuilder var bottom:some View {
        if session.work != nil {
            HStack {
                ProgressView(session.progress)
                Button(tr("取消","Cancel")) { session.work?.cancel();session.progress.cancel() }
            }.padding().background(.regularMaterial)
        } else if !session.files.isEmpty {
            Button(action:run) {
                Text(tool == .compose ? tr("生成 PDF","Create PDF") : tr("处理并预览","Process and preview")).frame(maxWidth:.infinity)
            }.prominent().padding().disabled(target < 0).accessibilityIdentifier("process")
        }
    }
    func run() {
        var action = step
        action.target = target
        let files = session.files
        session.start { folder,progress in
            session.preview = try await action.run(files,in:folder,progress:progress)
            try Task.checkCancellation()
            showOutput = true
        }
    }
}
extension View {
    @ViewBuilder func prominent() -> some View {
        if #available(iOS 26,*) { self.buttonStyle(.glassProminent).controlSize(.large) }
        else { self.buttonStyle(.borderedProminent).controlSize(.large) }
    }
}
struct Camera:UIViewControllerRepresentable {
    let done:(Result<VNDocumentCameraScan,Error>)->Void
    func makeCoordinator()->Delegate { Delegate(done) }
    func makeUIViewController(context:Context)->VNDocumentCameraViewController {
        let c = VNDocumentCameraViewController()
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ controller:VNDocumentCameraViewController,context:Context) {}
    final class Delegate:NSObject,VNDocumentCameraViewControllerDelegate {
        let done:(Result<VNDocumentCameraScan,Error>)->Void
        init(_ done:@escaping (Result<VNDocumentCameraScan,Error>)->Void) { self.done = done }
        func documentCameraViewControllerDidCancel(_ controller:VNDocumentCameraViewController) { done(.failure(CancellationError())) }
        func documentCameraViewController(_ controller:VNDocumentCameraViewController,didFailWithError error:Error) { done(.failure(error)) }
        func documentCameraViewController(_ controller:VNDocumentCameraViewController,didFinishWith scan:VNDocumentCameraScan) { done(.success(scan)) }
    }
    nonisolated static func write(_ scan:VNDocumentCameraScan,_ folder:URL,_ progress:Progress) async throws -> [URL] {
        progress.totalUnitCount = Int64(scan.pageCount)
        return try (0..<scan.pageCount).map { i in
            try autoreleasepool {
                try PDFProcessor.check(progress)
                let file = folder.appending(path:"Scan \(i+1).jpg")
                guard let data = scan.imageOfPage(at:i).jpegData(compressionQuality:0.95) else { throw Issue.write }
                try data.write(to:file,options:.completeFileProtection)
                progress.completedUnitCount += 1
                return file
            }
        }
    }
}
