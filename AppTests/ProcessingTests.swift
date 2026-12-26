import XCTest
import PDFKit
@testable import DocFlow

final class ProcessingTests:XCTestCase {
    func testComposeAndPreserve() throws {
        let folder = try Disk.job()
        defer { Disk.clean(folder) }
        let inputs = try [UIColor.red,UIColor.blue].enumerated().map { i,color in
            let file = folder.appending(path:"\(i).png")
            let img = Imaging.canvas(CGSize(width:1200,height:i == 0 ? 600:1600)) { c in
                c.setFillColor(color.cgColor)
                c.fill(CGRect(x:0,y:0,width:1200,height:1600))
            }
            try img.pngData()!.write(to:file)
            return file
        }
        let bytes = try Data(contentsOf:inputs[0])
        let result = try Imaging.compose(inputs.reversed(),paper:.fit,horizontal:false,target:100000,folder:folder,progress:Progress(totalUnitCount:1))
        let pdf = try XCTUnwrap(PDFDocument(url:result.files[0]))
        XCTAssertEqual(pdf.pageCount,2)
        XCTAssertLessThan(pdf.page(at:0)!.bounds(for:.mediaBox).width,842)
        XCTAssertEqual(pdf.page(at:1)!.bounds(for:.mediaBox).width,842,accuracy:1)
        XCTAssertEqual(try Data(contentsOf:inputs[0]),bytes)
        XCTAssertFalse(result.missed)
        XCTAssertThrowsError(try Disk.safe("../x"))
        XCTAssertNotEqual(try Disk.available(folder,"0","png"),inputs[0])
    }
}
