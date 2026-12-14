import SwiftUI
import FirebaseAuth
enum ProfileRoute: Hashable {
    case settings
    case darkMode
    case fontSize
    case goal
    case reminderDaily
    case summaryWeekly
    case profile
    case password
    case syncBackup
    case appVersion
    case privacyPolicy
    case termsOfService
}

struct SettingsView: View {
    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(AuthenticationGate.self) private var authenticationGate
    @Environment(HomeViewModel.self) private var library
    let onSignedOut: () -> Void
    @State private var isShowingDeleteConfirmation = false
    @State private var isShowingPasswordConfirmation = false
    @State private var deletionPassword = ""
    @State private var isDeletingAccount = false
    @State private var deletionErrorMessage: String?
    @State private var accountAccessError: String?

    var body: some View {
        ZStack {
            AppTheme.background
                .ignoresSafeArea()

            List {
                Section("Appearance"){
                    NavigationLink(value: ProfileRoute.darkMode) {
                        rowDesign("Dark Mode", "moon", .indigo)
                    }
                    NavigationLink(value: ProfileRoute.fontSize) {
                        rowDesign("Font Size", "textformat.size", .orange)
                    }
                }

                Section("Reading"){
                    NavigationLink(value: ProfileRoute.goal) {
                        rowDesign("Daily Goal", "flag", .red)
                    }
                }

                Section("Notifications"){
                    NavigationLink(value: ProfileRoute.reminderDaily) {
                        rowDesign("Daily Reminder", "bell", .orange)
                    }
                    NavigationLink(value: ProfileRoute.summaryWeekly) {
                        rowDesign("Weekly Summary", "chart.bar", .purple)
                    }
                }

                Section("Account") {
                    protectedAccountLink(
                        route: .profile,
                        title: "Edit Profile",
                        icon: "person",
                        color: .indigo,
                        action: .editProfile
                    )
                    protectedAccountLink(
                        route: .password,
                        title: "Change Password",
                        icon: "lock",
                        color: .gray,
                        action: .changePassword
                    )
                    protectedAccountLink(
                        route: .syncBackup,
                        title: "Sync & Backup",
                        icon: "icloud",
                        color: .green,
                        action: .syncAndBackup
                    )
                    if authViewModel.isSignedIn {
                        Button {
                            isShowingDeleteConfirmation = true
                        } label: {
                            rowDesign("Delete Account", "trash", .red)
                        }
                        .disabled(isDeletingAccount)
                    }

                    Button {
                        handleAccountAccess()
                    } label: {
                        rowDesign(
                            authViewModel.isSignedIn ? "Sign Out" : "Sign In or Sign Up",
                            authViewModel.isSignedIn
                                ? "rectangle.portrait.and.arrow.right"
                                : "person.crop.circle.badge.checkmark",
                            authViewModel.isSignedIn ? .red : .indigo
                        )
                    }
                }

                Section("About") {
                    NavigationLink(value: ProfileRoute.appVersion) {
                        rowDesign("App Version", "info.circle", .gray)
                    }
                    NavigationLink(value: ProfileRoute.privacyPolicy) {
                        rowDesign("Privacy Policy", "hand.raised", .gray)
                    }
                    NavigationLink(value: ProfileRoute.termsOfService) {
                        rowDesign("Terms of Service", "doc.text", .gray)
                    }
                }
            }
            .foregroundStyle(.primary)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
        }
        .confirmationDialog(
            "Delete your account?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Account", role: .destructive) {
                beginVerifiedAccountDeletion()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your synchronized books, documents, reading progress, notes, and account will be permanently deleted. This cannot be undone.")
        }
        .alert("Verify Account Deletion", isPresented: $isShowingPasswordConfirmation) {
            SecureField("Password", text: $deletionPassword)
            Button("Verify and Delete", role: .destructive) {
                Task { await deletePasswordAccount() }
            }
            .disabled(deletionPassword.isEmpty)
            Button("Cancel", role: .cancel) {
                deletionPassword = ""
            }
        } message: {
            Text("Enter your password to confirm permanent account deletion.")
        }
        .alert(
            "Account Could Not Be Deleted",
            isPresented: Binding(
                get: { deletionErrorMessage != nil },
                set: { if !$0 { deletionErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                deletionErrorMessage = nil
            }
        } message: {
            Text(deletionErrorMessage ?? "")
        }
        .alert(
            "Sign Out Failed",
            isPresented: Binding(
                get: { accountAccessError != nil },
                set: { if !$0 { accountAccessError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { accountAccessError = nil }
        } message: {
            Text(accountAccessError ?? "")
        }
    }

    @MainActor
    private func handleAccountAccess() {
        if authViewModel.isSignedIn {
            if authViewModel.signOut() {
                onSignedOut()
            } else {
                accountAccessError = authViewModel.errorMessage ?? "Please try again."
            }
        } else {
            authenticationGate.requestAuthentication(
                reason: "Sign in or create an account to access your library, reading progress, and synchronized notes."
            )
        }
    }

    @ViewBuilder
    private func protectedAccountLink(
        route: ProfileRoute,
        title: String,
        icon: String,
        color: Color,
        action: AuthenticationGate.PendingAction
    ) -> some View {
        if authViewModel.isSignedIn {
            NavigationLink(value: route) {
                rowDesign(title, icon, color)
            }
        } else {
            Button {
                authenticationGate.perform(action, isAuthenticated: false)
            } label: {
                rowDesign(title, icon, color)
            }
        }
    }

    @MainActor
    private func beginVerifiedAccountDeletion() {
        switch authViewModel.accountDeletionVerification {
        case .password:
            deletionPassword = ""
            isShowingPasswordConfirmation = true
        case .google:
            Task { await deleteGoogleAccount() }
        case .unsupported:
            deletionErrorMessage = AccountDeletionError.unsupportedProvider.localizedDescription
        }
    }

    @MainActor
    private func deletePasswordAccount() async {
        guard !isDeletingAccount else { return }
        isDeletingAccount = true
        defer { isDeletingAccount = false }

        do {
            let password = deletionPassword
            deletionPassword = ""
            let user = try await authViewModel.reauthenticateForAccountDeletion(password: password)
            try await permanentlyDeleteAccount(user)
        } catch {
            deletionErrorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteGoogleAccount() async {
        guard !isDeletingAccount else { return }
        isDeletingAccount = true
        defer { isDeletingAccount = false }

        do {
            let user = try await authViewModel.reauthenticateWithGoogleForAccountDeletion()
            try await permanentlyDeleteAccount(user)
        } catch {
            deletionErrorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func permanentlyDeleteAccount(_ user: FirebaseAuth.User) async throws {
        let userID = user.uid
        try await library.deleteCloudAccountData(userID: userID)
        try await authViewModel.deleteCurrentUser(user)
        library.removeLocalAccountData(userID: userID)
        onSignedOut()
    }

    private func rowDesign(_ title: String, _ iconName: String, _ color: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: iconName)
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(color)
                        .opacity(0.15)
                )

            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView(onSignedOut: {})
            .environmentObject(AuthViewModel())
            .environment(HomeViewModel())
            .environment(AuthenticationGate())
    }
}
