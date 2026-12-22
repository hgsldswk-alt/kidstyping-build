import Foundation
import SwiftUI
import WorksheetKit

@main
struct KidsTypingApp: App {
    private let directory: URL = {
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent("KidsTypingUITest", isDirectory: true)
            try? FileManager.default.removeItem(at: temp)
            return temp
        }
        return URL.applicationSupportDirectory.appendingPathComponent("KidsTyping", isDirectory: true)
    }()

    var body: some Scene {
        WindowGroup { KeyPalsGame(directory: directory) }
    }
}
