import SwiftUI
import FirebaseAuth

struct SyncBackupView: View {
    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(HomeViewModel.self) private var library

    @State private var syncMessage: String?

    var body: some View {
        SettingsPage(title: "Sync & Backup") {
            Section("Status") {
                LabeledContent("Account", value: authViewModel.isSignedIn ? "Signed in" : "Guest")
                LabeledContent("Books", value: library.books.count, format: .number)
                LabeledContent("Notes", value: library.notes.count, format: .number)

                if library.isLoadingBooks {
                    HStack {
                        Text("Syncing")
                        Spacer()
                        ProgressView()
                    }
                }
            }

            Section {
                Button("Sync Now") {
                    Task { await syncNow() }
                }
                .disabled(!authViewModel.isSignedIn || library.isLoadingBooks)
            } footer: {
                Text(
                    authViewModel.isSignedIn
                        ? "Books, progress, and notes are synchronized with your account."
                        : "Sign in to synchronize your library, progress, and notes across devices."
                )
            }

            if let libraryErrorMessage = library.libraryErrorMessage {
                Section {
                    Text(libraryErrorMessage)
                        .foregroundStyle(.red)
                }
            } else if let syncMessage {
                Section {
                    Label(syncMessage, systemImage: "checkmark.icloud")
                        .foregroundStyle(.green)
                }
            }
        }
    }

    private func syncNow() async {
        guard let userID = authViewModel.currentUser?.uid else { return }
        syncMessage = nil
        await library.loadUserLibrary(userID: userID)
        if library.libraryErrorMessage == nil {
            syncMessage = "Your library is up to date."
        }
    }
}

#Preview {
    NavigationStack {
        SyncBackupView()
            .environmentObject(AuthViewModel())
            .environment(HomeViewModel())
    }
}
