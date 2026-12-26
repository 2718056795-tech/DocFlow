import SwiftUI
import VisionKit

@main struct DocFlowApp:App {
    @State private var library = Library()
    var body:some Scene {
        WindowGroup { Root().environment(library) }
    }
}

struct Root:View {
    @Environment(Library.self) var library
    @Environment(\.scenePhase) var phase
    @State private var settings = false
    @AppStorage("favorites") var favorites = ""
    @AppStorage("quick") var quick = "compose,compress,merge,ocr"
    @AppStorage("recent") var recent = ""
    @State var homeQuery = ""
    @State var toolQuery = ""
    @State var fileQuery = ""
    @State var reorder = false
    @State var removing:Record?
    @State var grid = false
    var body:some View {
        @Bindable var library = library
        TabView {
            NavigationStack { home }.tabItem { Label(tr("首页","Home"),systemImage:"house") }
            NavigationStack { tools }.tabItem { Label(tr("工具","Tools"),systemImage:"square.grid.2x2") }
            NavigationStack { scan }.tabItem { Label(tr("扫描","Scan"),systemImage:"viewfinder") }
            NavigationStack { files }.tabItem { Label(tr("文件","Files"),systemImage:"folder") }
        }
        .sheet(item:$library.selection,onDismiss:{ library.selection = nil }) { launch in
            Composer(launch:launch).onDisappear { }
        }
        .sheet(isPresented:$settings) { Settings() }
        .sheet(item:$library.viewing) { record in
            NavigationStack {
                Preview(product:Product(files:record.files),saved:record,name:"")
                .toolbar {
                    ToolbarItem(placement:.confirmationAction) { Button(tr("完成","Done")) { library.viewing = nil } }
                }
            }
        }
        .onOpenURL { file in if file.isFileURL { library.selection = Launch(tool:.store,files:[file]) } }
        .problem($library.error)
        .task { Disk.clean(Disk.scratch); await library.reload() }
        #if STANDALONE
        .onChange(of:phase,initial:true) { _,value in
            if value == .active {
                Task {
                    do { try await Repository.shared.receive() } catch { library.error = error.localizedDescription }
                    await library.reload()
                }
            }
        }
        #endif
    }
    func unpack(_ value:String)->[Tool] { value.split(separator:",").compactMap { Tool(rawValue:String($0)) } }
    func pack(_ value:[Tool])->String { value.map(\.rawValue).joined(separator:",") }
    func open(_ tool:Tool, scan:Bool = false) {
        recent = pack([tool]+unpack(recent).filter { $0 != tool }.prefix(3))
        library.selection = Launch(tool:tool,scan:scan)
    }
    func row(_ tool:Tool)->some View {
        Button { open(tool) } label: {
            Label { Text(tool.name).foregroundStyle(.primary) } icon: { Image(systemName:tool.symbol).foregroundStyle(.tint) }
                .frame(maxWidth:.infinity,minHeight:36,alignment:.leading).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("tool-"+tool.rawValue)
        .contextMenu {
            Button(tr("切换收藏","Toggle favorite"),systemImage:"star") { toggle(tool) }
            Button(tr("切换首页快捷工具","Toggle on Home"),systemImage:"house") {
                let list = unpack(quick)
                quick = pack(list.contains(tool) ? list.filter { $0 != tool } : list+[tool])
            }
        }
    }
    func toggle(_ tool:Tool) {
        let list = unpack(favorites)
        favorites = pack(list.contains(tool) ? list.filter { $0 != tool } : list+[tool])
    }
    func matches(_ query:String)->[Tool] {
        Tool.allCases.filter { query.isEmpty || ($0.info.0+$0.info.1).localizedCaseInsensitiveContains(query) }
    }
    var home:some View {
        List {
            if homeQuery.isEmpty {
                Section {
                    Button { open(.store) } label: {
                        Label(tr("导入文件","Import files"),systemImage:"plus").frame(maxWidth:.infinity)
                    }.prominent().listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                Section {
                    ForEach(unpack(quick)) { row($0) }.onMove { from,to in
                        var list = unpack(quick)
                        list.move(fromOffsets:from,toOffset:to)
                        quick = pack(list)
                    }
                } header: {
                    HStack { Text(tr("快捷工具","Quick tools"));Spacer();EditButton() }
                }
                if !favorites.isEmpty {
                    Section(tr("收藏","Favorites")) { ForEach(unpack(favorites)) { row($0) } }
                }
                if !library.records.isEmpty {
                    Section(tr("最近处理","Recent")) { ForEach(library.records.prefix(5)) { recordRow($0) } }
                }
            } else {
                ForEach(matches(homeQuery)) { row($0) }
                ForEach(filtered(homeQuery)) { recordRow($0) }
            }
        }.navigationTitle("DocFlow").searchable(text:$homeQuery,prompt:tr("搜索工具或文件","Search tools and files"))
        .toolbar { preferences }
    }
    var tools:some View {
        List {
            if toolQuery.isEmpty && !recent.isEmpty {
                Section(tr("最近使用","Recent tools")) { ForEach(unpack(recent)) { row($0) } }
            }
            ForEach(groups,id:\.self) { group in
                Section(group) {
                    ForEach(matches(toolQuery).filter { $0.group == group }) { tool in
                        HStack {
                            row(tool)
                            Button { toggle(tool) } label: {
                                Image(systemName:unpack(favorites).contains(tool) ? "star.fill" : "star").frame(width:44,height:44)
                            }.buttonStyle(.borderless).accessibilityLabel(tr("切换收藏","Toggle favorite"))
                        }
                    }
                }
            }
        }.navigationTitle(tr("工具","Tools")).searchable(text:$toolQuery,prompt:tr("搜索工具","Find a tool"))
    }
    var groups:[String] {
        matches(toolQuery).map(\.group).reduce(into:[]) { if !$0.contains($1) { $0.append($1) } }
    }
    var scan:some View {
        List {
            Section {
                VStack(spacing:16) {
                    Image(systemName:"doc.viewfinder").font(.system(size:62,weight:.light)).foregroundStyle(.tint).accessibilityHidden(true)
                    if VNDocumentCameraViewController.isSupported {
                        Button(tr("扫描文稿","Scan document")) { open(.compose,scan:true) }.prominent()
                    } else { Text(tr("此设备无法使用文稿相机","Document camera unavailable")).foregroundStyle(.secondary) }
                }.frame(maxWidth:.infinity).padding(.vertical,22)
            }.listRowBackground(Color.clear)
            Section(tr("照片与文件","Photos and files")) {
                row(.compose)
                row(.ocr)
                row(.searchable)
            }
        }.navigationTitle(tr("扫描","Scan"))
    }
    func filtered(_ q:String)->[Record] { library.records.filter { r in q.isEmpty || r.names.contains { $0.localizedCaseInsensitiveContains(q) } } }
    func recordRow(_ record:Record)->some View {
        Button { library.viewing = record } label: {
            HStack {
                Thumbnail(url:record.files[0])
                VStack(alignment:.leading,spacing:4) {
                    Text(record.names[0]).lineLimit(2).truncationMode(.middle)
                    Text((Tool(rawValue:record.operation)?.name ?? "DocFlow")+" · "+record.date.formatted(date:.abbreviated,time:.shortened))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if record.names.count>1 { Text("×\(record.names.count)") }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
        .contextMenu {
            ForEach(Tool.allCases.filter { tool in
                tool == .store ? false : record.files.allSatisfy { file in
                    tool == .rename || tool == .zip || (tool == .unzip ? file.pathExtension.lowercased() == "zip" : (tool.acceptsPhotos ? file.isPhoto : file.isPDF))
                }
            }) { tool in
                Button(tool.name,systemImage:tool.symbol) { library.selection = Launch(tool:tool,files:record.files) }
            }
            Button(tr("删除副本","Delete copies"),systemImage:"trash",role:.destructive) { removing = record }
        }
    }
    var files:some View {
        Group {
            if library.records.isEmpty {
                ContentUnavailableView {
                    Label(tr("暂无文件","No files yet"),systemImage:"folder")
                } description: { Text(tr("在此查看保存在本机的副本。","Copies saved on this device appear here.")) }
                actions: { Button(tr("导入文件","Import files")) { open(.store) }.prominent() }
            } else if grid {
                ScrollView {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:160))]) {
                        ForEach(filtered(fileQuery)) { recordRow($0).padding(10) }
                    }.padding()
                }
            } else {
                List(filtered(fileQuery)) { record in
                    recordRow(record).swipeActions {
                        Button(tr("删除","Delete"),role:.destructive) { removing = record }
                    }
                }
            }
        }.navigationTitle(tr("文件","Files")).searchable(text:$fileQuery)
        .toolbar {
            ToolbarItemGroup(placement:.topBarTrailing) {
                Button(tr("导入","Import"),systemImage:"plus") { open(.store) }
                Button(tr("切换视图","Change layout"),systemImage:grid ? "list.bullet" : "square.grid.2x2") { grid.toggle() }
            }
            preferences
        }
        .confirmationDialog(tr("删除本次处理的所有副本？","Delete all copies in this batch?"),isPresented:Binding(get:{removing != nil},set:{if !$0 { removing = nil }}),titleVisibility:.visible,presenting:removing) { r in
            Button(tr("删除副本","Delete copies"),role:.destructive) { library.erase(r) }
        }
    }
    var preferences:some ToolbarContent {
        ToolbarItem(placement:.topBarTrailing) {
            Button(tr("设置","Settings"),systemImage:"gearshape") { settings = true }.accessibilityIdentifier("settings")
        }
    }
}
struct Settings:View {
    @Environment(Library.self) var library
    @Environment(\.dismiss) var dismiss
    @State var confirm = false
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink(tr("隐私政策","Privacy")) {
                        ScrollView {
                            Text(tr("无需账号。DocFlow 在本机处理文档，不收集文档、行为或广告数据。仅在扫描时请求相机权限。照片由你逐项选择。副本保存在本机，直到你删除。文件提供方可能联网获取原件，主动分享的内容受接收方政策约束。","DocFlow processes documents locally without accounts, analytics or ads. Camera access is used for scanning. You select individual photos. Local copies remain until deleted. File providers may download originals. Shared copies follow the recipient’s policy.")).padding()
                        }.navigationTitle(tr("隐私政策","Privacy"))
                    }
                    NavigationLink(tr("开源许可","Licenses")) {
                        List(["NOTICE","iToolbox","ZIPFoundation"],id:\.self) { key in
                            NavigationLink(key) {
                                ScrollView { Text(license(key)).font(.footnote).textSelection(.enabled).padding() }
                            }
                        }
                    }
                    Link(tr("技术支持","Support"),destination:URL(string:"https://github.com/2718056795-tech/DocFlow/issues")!)
                }
                Button(tr("清理临时文件","Clear temporary files")) { Disk.clean(Disk.scratch) }
                Button(tr("清除所有本地副本和记录","Clear copies and history"),role:.destructive) { confirm = true }
                LabeledContent(tr("版本","Version"),value:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "")
            }.navigationTitle(tr("设置","Settings")).toolbar { Button(tr("完成","Done")) { dismiss() } }
            .confirmationDialog(tr("永久清除所有副本和处理记录？","Permanently clear all copies and history?"),isPresented:$confirm,titleVisibility:.visible) {
                Button(tr("清除","Clear"),role:.destructive) { library.erase(nil);dismiss() }
            }
        }
    }
    func license(_ name:String)->String {
        guard let u = Bundle.main.url(forResource:name,withExtension:"txt") else { return name }
        return (try? String(contentsOf:u,encoding:.utf8)) ?? name
    }
}
