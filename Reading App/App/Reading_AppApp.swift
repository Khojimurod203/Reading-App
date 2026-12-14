import SwiftUI
import FirebaseCore

@main
struct Reading_AppApp: App {
    @StateObject private var coordinator = AppCoordinator()
    @AppStorage("appearance.mode") private var appearanceMode = AppAppearance.system.rawValue

    private var preferredColorScheme: ColorScheme? {
        AppAppearance(rawValue: appearanceMode)?.colorScheme
    }

    init() {
        FirebaseAppCheckConfigurator.configure()
        FirebaseApp.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(coordinator)
                .environmentObject(coordinator.authViewModel)
                .preferredColorScheme(preferredColorScheme)
        }
    }
}
