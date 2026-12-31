import UIKit
import XCTest
@testable import TinySteps

final class ArtAssetsTests: XCTestCase {
    func testEveryArtImageSetLoadsFromAppBundle() {
        let names = ArtManifest.names
        XCTAssertFalse(names.isEmpty)
        XCTAssertEqual(names.count, Set(names).count)
        for name in names {
            autoreleasepool {
                let image = UIImage(named: name, in: .main, compatibleWith: nil)
                XCTAssertNotNil(image, "Missing or unreadable imageset: \(name)")
            }
        }
    }
}
