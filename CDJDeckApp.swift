import SwiftUI

@main
struct CDJDeckApp: App {
    @StateObject private var model = DeckModel()

    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(model)
        }
    }
}
