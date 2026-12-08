import SwiftUI
import AppKit

@main
struct BuddhaSutraApp: App {
    init() {
        // `swift run`으로 실행해도 일반 앱처럼 창과 키보드 포커스를 받도록
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("불경 독송 길잡이") {
            ContentView()
                .frame(minWidth: 860, minHeight: 600)
        }
    }
}
