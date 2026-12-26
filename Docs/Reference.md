# iToolbox dev 只读审计

基线 [7d97d64](https://github.com/2718056795-tech/iToolbox/tree/7d97d64d85f01dc396bb1b808fb3f4c2144f7cc0)。检查目录、工程、构建与文档相关调用链，未运行原应用，未逐行审计无关模块。项目是多工具集合。App 放 SwiftUI 工作区，Core 同时服务 Package.swift 测试和应用，Shared 与 Widget 用于独立版，Native 桥接 C++，Resources 与脚本另装 CAD 等资源。project.yml 面向 iPhone 17.0 起，版本 0.3.23 (41)。dev.yml 用 XcodeGen、swift test、两种无签名包和回环测试。dev-ui.yml 将布局、导航、导入、媒体分开，xcresulttool 提取截图。新工程需重写双设备配置和扩展边界。

- PDFWorkspace → PDFSession → PDFBook。工作区导入、多选、范围、缩略图拖放、预览、导出与表格入口。Book 以 UUID 区分同源重复页，旋转归一，记录撤销，500 页保护。PDFProcessor 分开检查复制、修改、组装和加密状态，临时目录事务式发布。原压缩只在普通重写、系统优化和未编辑原件中选小，无字节目标。
- PDFRaster 取 CropBox/MediaBox 交集，合并旋转，缩略图 384、识别 2048、PNG 2400、预览 2880 长边。PDFPageText 优先嵌入文字，后用 Vision accurate。PDFSearch 使用 CoreText 和页坐标映射创建不可见文字，重开核验搜索样本与重复行。扫描 OCR 仍可能错字。
- TableExtractorView 管理图片/PDF 来源、取消、单元格校正和分享。TableReader 串行最多 30 页，26 起 RecognizeDocumentsRequest，否则 OCR 位置估列。ExtractedTable 限 500×64，合并区仅左上保值，CSV 有 BOM、转义和公式防护。ExcelWorkbook 直接写 OOXML 和 ZIP，数值与标识符分型，无需 ExcelJS。需要补跨度、跨页校正和置信提示。
- MediaProcessor 做下采样、白底、逐图编码、PDF。ImportPicker 处理弹出时机，ImportItem 管理 security scope、协调读取、临时副本和粘贴来源，FilteredFolder 用于目录筛选。新应用单独管理持久副本、临时任务和用户主动分享。
- WhisperEngine 经 AVAudio PCM 和 Native/ITBWhisper 桥调用本地 whisper.cpp，WhisperStore 处理模型验证副本和中断恢复。需要另审权重及包体，未移植。排除电量、硬件、社交下载、无线服务、CAD、光学、视频等整个无关依赖树。
