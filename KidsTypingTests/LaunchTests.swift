import XCTest
import SwiftUI
import WorksheetKit

final class LaunchTests: XCTestCase {
    func testGameRootBuildsWithAFreshDirectory() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let host = UIHostingController(rootView: KeyPalsGame(directory: dir))
        host.loadViewIfNeeded()
        XCTAssertNotNil(host.view)
    }
}
