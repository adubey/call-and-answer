import SwiftUI

@main
struct CallAndAnswerApp: App {
    @StateObject private var model = AppModel()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        if CommandLine.arguments.contains("--selftest") {
            Task { @MainActor in exit(await SelfTest.run() ? 0 : 1) }
        }
    }

    var body: some Scene {
        WindowGroup("Call and Answer") {
            ContentView(model: model, trainer: model.trainer)
        }
        .windowResizability(.contentMinSize)
    }
}
