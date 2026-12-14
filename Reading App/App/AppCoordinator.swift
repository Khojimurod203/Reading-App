import Foundation
import Combine

enum AppState {
    case onboarding
    case main
}

class AppCoordinator: ObservableObject {
    @Published var appState: AppState
    let authViewModel = AuthViewModel()

    init() {
        let seenOnboarding = UserDefaults.standard.bool(forKey: "hasSeenOnboarding")
        if !seenOnboarding {
            self.appState = .onboarding
        } else {
            self.appState = .main
        }

    }

    func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: "hasSeenOnboarding")
        appState = .main
    }
}
