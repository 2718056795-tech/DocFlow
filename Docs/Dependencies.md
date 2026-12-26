# 依赖与分发清单

|组件|来源、许可与版本|用途和选择|
|---|---|---|
|SwiftUI、UIKit、PDFKit、Core Graphics、ImageIO、Vision、VisionKit、Core Image、Quick Look、PhotosUI|Apple SDK，系统提供，按开发者协议分发|17 起用公开 API，26 的文档结构和玻璃需 availability 检测。无需附带字体或模型|
|[iToolbox](https://github.com/2718056795-tech/iToolbox/tree/7d97d64d85f01dc396bb1b808fb3f4c2144f7cc0)|Apache-2.0，保留 LICENSE，变更见资源说明与文件头|仅移植文档子集及测试，原仓库未见独立 NOTICE|
|[ZIPFoundation](https://github.com/weichsel/ZIPFoundation/releases/tag/0.9.21)|MIT，0.9.21，e7048f0569f0ba37df26f8357f560b9d25e9a284，检查时最新 release|SwiftPM，清单支持 iOS，Apple Compression，保留 MIT 原文。读档限定路径、文件类型、数量和解压预算|
|[XcodeGen](https://github.com/yonaskolb/XcodeGen/releases/tag/2.49.1)|MIT，2.49.1，下载校验 SHA256|只在构建机生成工程。GitHub checkout、upload-artifact 仅 CI 使用，不随包发行|

无 CDN、运行时脚本、模型或远端推理。PDF 与 Excel 先采用原生实现。pdf-lib、exceljs、docx、mammoth.js、PptxGenJS、PapaParse、jsdiff、signature_pad、Ink、mind-map、markmap 暂不引入，减少 JS 桥、内存与许可链。OpenCV、PaddleOCR、Tesseract、ZXing、libarchive、GRDB 暂无必须替换系统能力的实测证据。Whisper、Argmax、llama.cpp、MLX 权重另审。上述候选均未批准分发，未逐库完成维护及传递依赖审计。新增前检查最新提交、最低系统、ARM64 及模拟器、许可原文、版权、专利、模型与字体许可、包体和隐私清单。GPL/AGPL 与商业条款单列审查。
