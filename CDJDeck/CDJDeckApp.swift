import SwiftUI

@main
struct CDJDeckApp: App {
    @StateObject private var settings: Settings
    @StateObject private var model: DeckModel

    init() {
        let shared = Settings()
        _settings = StateObject(wrappedValue: shared)
        _model = StateObject(wrappedValue: DeckModel(settings: shared))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(settings)
                .environmentObject(model.library)
                .environmentObject(model.network)
        }
    }
}
