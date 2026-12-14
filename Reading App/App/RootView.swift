import SwiftUI
import UIKit

enum AppTheme {
    static let background = adaptive(light: 0xF5F1E9, dark: 0x121411)
    static let surface = adaptive(light: 0xFFFFFF, dark: 0x20231F)
    static let elevatedSurface = adaptive(light: 0xFDFCF9, dark: 0x292D27)
    static let primaryText = adaptive(light: 0x1C1C1A, dark: 0xF4F1E8)
    static let secondaryText = adaptive(light: 0x6B6A63, dark: 0xB9B8B0)
    static let subtleFill = adaptive(light: 0xE8E5DA, dark: 0x343831)
    static let divider = adaptive(light: 0xDDD9CD, dark: 0x44483F)
    static let accentText = adaptive(light: 0x2A5039, dark: 0x8FD4AC)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((value >> 16) & 0xFF) / 255,
                green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

struct RootView: View {
    @EnvironmentObject var coordinator: AppCoordinator
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearance.mode") private var appearanceMode = AppAppearance.system.rawValue

    private var preferredColorScheme: ColorScheme? {
        AppAppearance(rawValue: appearanceMode)?.colorScheme
    }

    var body: some View {
        Group {
            if coordinator.appState == .onboarding {
                OnboardingView()
            } else {
                MainTabView()
            }
        }
        .preferredColorScheme(preferredColorScheme)
        // Pick up profile changes (e.g. a new photo) made on another device.
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await authViewModel.reloadCurrentUser() }
            }
        }
    }
}
